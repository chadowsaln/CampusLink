"""Business logic for summarization, concept explanation, and grounded Firestore RAG chat."""

from __future__ import annotations

import json
import re
from typing import Any

from app.core.errors import ForbiddenError, NotFoundError, ValidationApiError
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.rag.retriever import RagRetriever, RetrievedChunk
from app.modules.tutor.schemas import (
    ChatRequest,
    ChatResponse,
    CitationItem,
    ExplainRequest,
    ExplainResponse,
    QuotaMeResponse,
    SummarizeRequest,
    SummarizeResponse,
    UsageMetrics,
)

_JSON_FENCE_RE = re.compile(r"```(?:json)?\s*(.*?)\s*```", re.DOTALL)


def _format_rag_context(chunks: list[RetrievedChunk]) -> str:
    blocks: list[str] = []
    for idx, chunk in enumerate(chunks, start=1):
        page_label = f"Page {chunk.page_number}" if chunk.page_number else "Page N/A"
        blocks.append(f"[Source {idx} | {page_label}]\n{chunk.content}")
    return "\n\n---\n\n".join(blocks)


def _language_instruction(language: str) -> str:
    if language == "ar":
        return (
            "Respond clearly in Modern Standard Arabic (العربية الفصحى المبسّطة), "
            "keeping standard technical/scientific terms in English inside parentheses when helpful."
        )
    return "Respond clearly in well-structured academic English."


def _try_extract_summary_json(raw: str) -> tuple[str, list[str]]:
    candidate = raw.strip()
    fence = _JSON_FENCE_RE.search(candidate)
    if fence:
        candidate = fence.group(1).strip()
    try:
        parsed = json.loads(candidate)
        if isinstance(parsed, dict) and isinstance(parsed.get("summary"), str):
            terms = [str(t).strip() for t in (parsed.get("key_terms") or []) if str(t).strip()]
            return parsed["summary"].strip(), terms[:15]
    except json.JSONDecodeError:
        pass
    return raw.strip(), []


class TutorService:
    def __init__(
        self,
        *,
        firebase: FirebaseAdminClient,
        quota_service: QuotaService,
        ai_gateway: AiGatewayService,
        retriever: RagRetriever,
    ) -> None:
        self._firebase = firebase
        self._quota_service = quota_service
        self._ai_gateway = ai_gateway
        self._retriever = retriever

    async def get_my_quota(self, user_id: str) -> QuotaMeResponse:
        snapshot = await self._quota_service.get_user_quota_snapshot(user_id)
        return QuotaMeResponse.model_validate(snapshot)

    async def summarize(
        self,
        *,
        user_id: str,
        payload: SummarizeRequest,
    ) -> SummarizeResponse:
        snapshot = await self._quota_service.check_ai_request_quota(user_id)
        university_id = snapshot.get("university_id")

        chunks: list[RetrievedChunk] = []
        session_title = "Text Summary"
        course_id = payload.course_id

        if payload.document_id:
            doc, chunks = await self._retriever.get_ordered_chunks(
                document_id=payload.document_id,
                user_id=user_id,
                max_chunks=24,
            )
            if not chunks:
                raise ValidationApiError("Document contains no indexed chunks to summarize")
            session_title = f"Summary: {doc.get('title', 'Document')}"
            if course_id is None and doc.get("course_id"):
                course_id = str(doc["course_id"])
            source_material = _format_rag_context(chunks)
        else:
            source_material = (payload.text or "").strip()

        detail_guidance = {
            "brief": "Produce a concise high-yield overview (3-5 bullet sections).",
            "standard": (
                "Produce a structured study summary with clear Markdown headings, "
                "bullet points, and page references like [Page X]."
            ),
            "deep": (
                "Produce a thorough exam-ready study guide covering all core concepts, "
                "formulas, definitions, relationships, and exact [Page X] citations."
            ),
        }[payload.detail_level]

        system_prompt = (
            "You are CampusLink AI Tutor. "
            f"{_language_instruction(payload.language)} {detail_guidance} "
            "Ground every point strictly in the provided material. "
            'Return a valid JSON object with keys "summary" (Markdown string) '
            'and "key_terms" (array of 5-12 key terminology strings).'
        )

        completion = await self._ai_gateway.chat_complete(
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": f"Source Material:\n\n{source_material}"},
            ],
            temperature=0.2,
            max_tokens=2200 if payload.detail_level == "deep" else 1400,
            json_mode=True,
        )

        summary_md, key_terms = _try_extract_summary_json(completion.content)
        citations = [CitationItem.model_validate(c.to_citation()) for c in chunks[:8]]

        session_row = await self._firebase.create_ai_session(
            {
                "user_id": user_id,
                "university_id": str(university_id) if university_id else None,
                "course_id": course_id,
                "document_id": payload.document_id,
                "session_type": "summary",
                "title": session_title[:120],
                "model_used": completion.model_used,
            }
        )
        session_id = str(session_row["id"])

        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "user",
                "content": (
                    f"Summarize document ({payload.detail_level}, {payload.language})"
                    if payload.document_id
                    else f"Summarize text ({payload.detail_level}, {payload.language})"
                ),
            }
        )
        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "assistant",
                "content": summary_md,
                "structured_payload": {"key_terms": key_terms},
                "citations": [c.model_dump(mode="json") for c in citations],
                "prompt_tokens": completion.prompt_tokens,
                "completion_tokens": completion.completion_tokens,
                "model_used": completion.model_used,
                "cost_usd": completion.cost_usd,
            }
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            requests=1,
            tokens=completion.total_tokens,
            cost_usd=completion.cost_usd,
        )

        return SummarizeResponse(
            session_id=session_id,
            document_id=payload.document_id,
            language=payload.language,
            detail_level=payload.detail_level,
            summary=summary_md,
            key_terms=key_terms,
            citations=citations,
            usage=UsageMetrics(
                prompt_tokens=completion.prompt_tokens,
                completion_tokens=completion.completion_tokens,
                total_tokens=completion.total_tokens,
                cost_usd=completion.cost_usd,
                model_used=completion.model_used,
            ),
        )

    async def explain(
        self,
        *,
        user_id: str,
        payload: ExplainRequest,
    ) -> ExplainResponse:
        snapshot = await self._quota_service.check_ai_request_quota(user_id)
        university_id = snapshot.get("university_id")

        chunks, embed_tokens, embed_cost = await self._retriever.semantic_search(
            query=payload.topic,
            document_ids=payload.document_ids,
            user_id=user_id,
        )

        level_guidance = {
            "beginner": "Explain intuitively from first principles with everyday analogies.",
            "university": (
                "Explain at university lecture rigor with step-by-step derivations "
                "and worked examples."
            ),
            "advanced": (
                "Provide deep theoretical nuance, edge cases, formal proofs or complexity, "
                "and synthesis with related concepts."
            ),
        }[payload.level]

        system_prompt = (
            "You are CampusLink AI Tutor helping a student master a difficult concept. "
            f"{_language_instruction(payload.language)} {level_guidance} "
            "Use clean Markdown formatting. When course excerpts are provided, "
            "prioritize them and cite [Page X]."
        )

        user_prompt = f"Explain the following topic clearly:\n{payload.topic}"
        if chunks:
            user_prompt += f"\n\nRelevant excerpts from the student's documents:\n{_format_rag_context(chunks)}"

        completion = await self._ai_gateway.chat_complete(
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            temperature=0.3,
            max_tokens=1800,
        )

        total_tokens = completion.total_tokens + embed_tokens
        total_cost = round(completion.cost_usd + embed_cost, 6)
        citations = [CitationItem.model_validate(c.to_citation()) for c in chunks]

        primary_doc = payload.document_ids[0] if payload.document_ids else None
        session_row = await self._firebase.create_ai_session(
            {
                "user_id": user_id,
                "university_id": str(university_id) if university_id else None,
                "course_id": payload.course_id,
                "document_id": primary_doc,
                "session_type": "tutor",
                "title": f"Explain: {payload.topic}"[:120],
                "model_used": completion.model_used,
            }
        )
        session_id = str(session_row["id"])

        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "user",
                "content": payload.topic,
            }
        )
        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "assistant",
                "content": completion.content,
                "citations": [c.model_dump(mode="json") for c in citations],
                "prompt_tokens": completion.prompt_tokens + embed_tokens,
                "completion_tokens": completion.completion_tokens,
                "model_used": completion.model_used,
                "cost_usd": total_cost,
            }
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            requests=1,
            tokens=total_tokens,
            cost_usd=total_cost,
        )

        return ExplainResponse(
            session_id=session_id,
            topic=payload.topic,
            language=payload.language,
            level=payload.level,
            explanation=completion.content,
            citations=citations,
            usage=UsageMetrics(
                prompt_tokens=completion.prompt_tokens + embed_tokens,
                completion_tokens=completion.completion_tokens,
                total_tokens=total_tokens,
                cost_usd=total_cost,
                model_used=completion.model_used,
            ),
        )

    async def chat(
        self,
        *,
        user_id: str,
        payload: ChatRequest,
    ) -> ChatResponse:
        snapshot = await self._quota_service.check_ai_request_quota(user_id)
        university_id = snapshot.get("university_id")

        history_messages: list[dict[str, str]] = []
        session_doc_ids = list(payload.document_ids)
        session_id: str

        if payload.session_id:
            existing_session = await self._firebase.get_ai_session(payload.session_id)
            if existing_session is None:
                raise NotFoundError(f"AI session '{payload.session_id}' was not found")
            if str(existing_session.get("user_id")) != user_id:
                raise ForbiddenError("You do not own this AI chat session")
            session_id = payload.session_id

            if not session_doc_ids and existing_session.get("document_id"):
                session_doc_ids = [str(existing_session["document_id"])]

            past_rows = await self._firebase.get_session_messages(session_id, limit=10)
            for row in past_rows:
                role = str(row.get("role") or "")
                if role in {"user", "assistant"}:
                    history_messages.append({"role": role, "content": str(row.get("content") or "")})
        else:
            primary_doc = session_doc_ids[0] if session_doc_ids else None
            session_row = await self._firebase.create_ai_session(
                {
                    "user_id": user_id,
                    "university_id": str(university_id) if university_id else None,
                    "course_id": payload.course_id,
                    "document_id": primary_doc,
                    "session_type": "tutor",
                    "title": payload.message[:100],
                }
            )
            session_id = str(session_row["id"])

        chunks, embed_tokens, embed_cost = await self._retriever.semantic_search(
            query=payload.message,
            document_ids=session_doc_ids,
            user_id=user_id,
        )

        system_prompt = (
            "You are CampusLink RAG Study Assistant. "
            f"{_language_instruction(payload.language)} "
            "Answer strictly using the retrieved document excerpts when documents are attached. "
            "Cite page numbers inline like [Page X]. If the documents do not contain the answer, "
            "clearly state what is missing instead of fabricating facts."
        )

        messages: list[dict[str, str]] = [{"role": "system", "content": system_prompt}]
        messages.extend(history_messages)

        user_turn = payload.message
        if chunks:
            user_turn = (
                f"Retrieved Document Excerpts:\n{_format_rag_context(chunks)}\n\n"
                f"Student Question:\n{payload.message}"
            )
        messages.append({"role": "user", "content": user_turn})

        completion = await self._ai_gateway.chat_complete(
            messages=messages,
            temperature=0.2,
            max_tokens=1600,
        )

        total_tokens = completion.total_tokens + embed_tokens
        total_cost = round(completion.cost_usd + embed_cost, 6)
        citations = [CitationItem.model_validate(c.to_citation()) for c in chunks]

        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "user",
                "content": payload.message,
            }
        )
        assistant_row: dict[str, Any] = await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "assistant",
                "content": completion.content,
                "citations": [c.model_dump(mode="json") for c in citations],
                "prompt_tokens": completion.prompt_tokens + embed_tokens,
                "completion_tokens": completion.completion_tokens,
                "model_used": completion.model_used,
                "cost_usd": total_cost,
            }
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            requests=1,
            tokens=total_tokens,
            cost_usd=total_cost,
        )

        return ChatResponse(
            session_id=session_id,
            message_id=str(assistant_row["id"]),
            answer=completion.content,
            citations=citations,
            usage=UsageMetrics(
                prompt_tokens=completion.prompt_tokens + embed_tokens,
                completion_tokens=completion.completion_tokens,
                total_tokens=total_tokens,
                cost_usd=total_cost,
                model_used=completion.model_used,
            ),
        )
