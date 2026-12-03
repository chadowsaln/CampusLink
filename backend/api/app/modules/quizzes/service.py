"""Structured JSON quiz and flashcard generator with strict validation and auto-repair retry."""

from __future__ import annotations

import json
import re
from typing import TypeVar

from pydantic import BaseModel, ValidationError

from app.core.errors import UpstreamAiError, ValidationApiError
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.quizzes.schemas import (
    FlashcardsGenerateRequest,
    FlashcardsGenerateResponse,
    FlashcardsModelOutput,
    QuizGenerateRequest,
    QuizGenerateResponse,
    QuizModelOutput,
)
from app.modules.rag.retriever import RagRetriever
from app.modules.tutor.schemas import UsageMetrics
from app.modules.tutor.service import _format_rag_context, _language_instruction

TModel = TypeVar("TModel", bound=BaseModel)

_JSON_FENCE_RE = re.compile(r"```(?:json)?\s*(.*?)\s*```", re.DOTALL)


def _extract_json_str(raw: str) -> str:
    text = raw.strip()
    match = _JSON_FENCE_RE.search(text)
    if match:
        return match.group(1).strip()
    start = text.find("{")
    end = text.rfind("}")
    if start != -1 and end != -1 and end > start:
        return text[start : end + 1]
    return text


class QuizService:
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

    async def _complete_structured(
        self,
        *,
        messages: list[dict[str, str]],
        output_model: type[TModel],
        max_tokens: int,
    ) -> tuple[TModel, int, int, int, float, str]:
        total_prompt = 0
        total_completion = 0
        total_cost = 0.0
        model_used = ""

        attempt_messages = list(messages)
        last_error = ""

        for attempt in range(2):
            result = await self._ai_gateway.chat_complete(
                messages=attempt_messages,
                temperature=0.2 if attempt == 0 else 0.0,
                max_tokens=max_tokens,
                json_mode=True,
            )
            total_prompt += result.prompt_tokens
            total_completion += result.completion_tokens
            total_cost += result.cost_usd
            model_used = result.model_used

            cleaned = _extract_json_str(result.content)
            try:
                parsed_json = json.loads(cleaned)
                validated = output_model.model_validate(parsed_json)
                return (
                    validated,
                    total_prompt,
                    total_completion,
                    total_prompt + total_completion,
                    round(total_cost, 6),
                    model_used,
                )
            except (json.JSONDecodeError, ValidationError) as exc:
                last_error = str(exc)[:400]
                if attempt == 0:
                    attempt_messages = [
                        *messages,
                        {"role": "assistant", "content": result.content},
                        {
                            "role": "user",
                            "content": (
                                "Your previous response did not match the required JSON schema. "
                                f"Validation error: {last_error}. "
                                "Return ONLY a valid JSON object matching the exact schema."
                            ),
                        },
                    ]
                    continue

        raise UpstreamAiError(
            f"AI model failed to return valid structured JSON after retry: {last_error}"
        )

    async def generate_quiz(
        self,
        *,
        user_id: str,
        payload: QuizGenerateRequest,
    ) -> QuizGenerateResponse:
        snapshot = await self._quota_service.check_ai_request_quota(
            user_id,
            require_quiz_quota=True,
        )
        university_id = snapshot.get("university_id")

        doc, chunks = await self._retriever.get_ordered_chunks(
            document_id=payload.document_id,
            user_id=user_id,
            max_chunks=24,
        )
        if not chunks:
            raise ValidationApiError("Document contains no indexed chunks to generate a quiz")

        course_id = payload.course_id
        if course_id is None and doc.get("course_id"):
            course_id = str(doc["course_id"])

        allowed_types = ", ".join(payload.question_types)
        system_prompt = (
            "You are an expert university exam author for CampusLink. "
            f"{_language_instruction(payload.language)} "
            f"Generate EXACTLY {payload.question_count} questions at '{payload.difficulty}' "
            f"difficulty using only these types: [{allowed_types}]. "
            "For 'mcq', provide exactly 4 distinct options. "
            "For 'true_false', provide exactly 2 options (['صحيح', 'خطأ'] in Arabic or ['True', 'False'] in English). "
            "Return ONLY a strict JSON object with this exact shape:\n"
            "{\n"
            '  "quiz_title": "string",\n'
            '  "questions": [\n'
            "    {\n"
            '      "id": "q1",\n'
            '      "type": "mcq" | "true_false",\n'
            '      "question": "string",\n'
            '      "options": ["A", "B", "C", "D"],\n'
            '      "correct_index": 0,\n'
            '      "explanation": "educational explanation citing the concept",\n'
            '      "source_page": 1\n'
            "    }\n"
            "  ]\n"
            "}"
        )

        source_text = _format_rag_context(chunks)
        messages = [
            {"role": "system", "content": system_prompt},
            {
                "role": "user",
                "content": (
                    f"Document Title: {doc.get('title', 'Study Material')}\n\n"
                    f"Document Content:\n{source_text}"
                ),
            },
        ]

        (
            quiz_output,
            prompt_tokens,
            completion_tokens,
            total_tokens,
            cost_usd,
            model_used,
        ) = await self._complete_structured(
            messages=messages,
            output_model=QuizModelOutput,
            max_tokens=min(3500, 350 + payload.question_count * 220),
        )

        normalized_questions = [
            q.model_copy(update={"id": q.id or f"q{idx}"})
            for idx, q in enumerate(quiz_output.questions[: payload.question_count], start=1)
        ]

        session_row = await self._firebase.create_ai_session(
            {
                "user_id": user_id,
                "university_id": str(university_id) if university_id else None,
                "course_id": course_id,
                "document_id": payload.document_id,
                "session_type": "quiz",
                "title": quiz_output.quiz_title[:120],
                "model_used": model_used,
            }
        )
        session_id = str(session_row["id"])

        structured_payload = {
            "session_id": session_id,
            "quiz_title": quiz_output.quiz_title,
            "difficulty": payload.difficulty,
            "language": payload.language,
            "questions": [q.model_dump(mode="json") for q in normalized_questions],
        }

        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "user",
                "content": (
                    f"Generate {payload.question_count} {payload.difficulty} "
                    f"quiz questions ({payload.language})"
                ),
            }
        )
        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "assistant",
                "content": quiz_output.quiz_title,
                "structured_payload": structured_payload,
                "prompt_tokens": prompt_tokens,
                "completion_tokens": completion_tokens,
                "model_used": model_used,
                "cost_usd": cost_usd,
            }
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            requests=1,
            tokens=total_tokens,
            quizzes=1,
            cost_usd=cost_usd,
        )

        return QuizGenerateResponse(
            session_id=session_id,
            quiz_title=quiz_output.quiz_title,
            difficulty=payload.difficulty,
            language=payload.language,
            questions=normalized_questions,
            usage=UsageMetrics(
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
                total_tokens=total_tokens,
                cost_usd=cost_usd,
                model_used=model_used,
            ),
        )

    async def generate_flashcards(
        self,
        *,
        user_id: str,
        payload: FlashcardsGenerateRequest,
    ) -> FlashcardsGenerateResponse:
        snapshot = await self._quota_service.check_ai_request_quota(user_id)
        university_id = snapshot.get("university_id")

        doc, chunks = await self._retriever.get_ordered_chunks(
            document_id=payload.document_id,
            user_id=user_id,
            max_chunks=24,
        )
        if not chunks:
            raise ValidationApiError(
                "Document contains no indexed chunks to generate flashcards"
            )

        course_id = payload.course_id
        if course_id is None and doc.get("course_id"):
            course_id = str(doc["course_id"])

        system_prompt = (
            "You are an active-recall learning designer for CampusLink. "
            f"{_language_instruction(payload.language)} "
            f"Generate EXACTLY {payload.card_count} concise, high-retention study flashcards "
            "grounded strictly in the document. "
            "Return ONLY a strict JSON object with this exact shape:\n"
            "{\n"
            '  "deck_title": "string",\n'
            '  "cards": [\n'
            "    {\n"
            '      "id": "fc1",\n'
            '      "front": "concise question or term",\n'
            '      "back": "clear accurate answer or definition",\n'
            '      "hint": "optional memory cue",\n'
            '      "source_page": 1\n'
            "    }\n"
            "  ]\n"
            "}"
        )

        source_text = _format_rag_context(chunks)
        messages = [
            {"role": "system", "content": system_prompt},
            {
                "role": "user",
                "content": (
                    f"Document Title: {doc.get('title', 'Study Material')}\n\n"
                    f"Document Content:\n{source_text}"
                ),
            },
        ]

        (
            deck_output,
            prompt_tokens,
            completion_tokens,
            total_tokens,
            cost_usd,
            model_used,
        ) = await self._complete_structured(
            messages=messages,
            output_model=FlashcardsModelOutput,
            max_tokens=min(3500, 300 + payload.card_count * 140),
        )

        normalized_cards = [
            c.model_copy(update={"id": c.id or f"fc{idx}"})
            for idx, c in enumerate(deck_output.cards[: payload.card_count], start=1)
        ]

        session_row = await self._firebase.create_ai_session(
            {
                "user_id": user_id,
                "university_id": str(university_id) if university_id else None,
                "course_id": course_id,
                "document_id": payload.document_id,
                "session_type": "flashcards",
                "title": deck_output.deck_title[:120],
                "model_used": model_used,
            }
        )
        session_id = str(session_row["id"])

        structured_payload = {
            "session_id": session_id,
            "deck_title": deck_output.deck_title,
            "language": payload.language,
            "cards": [c.model_dump(mode="json") for c in normalized_cards],
        }

        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "user",
                "content": f"Generate {payload.card_count} flashcards ({payload.language})",
            }
        )
        await self._firebase.create_ai_message(
            {
                "session_id": session_id,
                "user_id": user_id,
                "role": "assistant",
                "content": deck_output.deck_title,
                "structured_payload": structured_payload,
                "prompt_tokens": prompt_tokens,
                "completion_tokens": completion_tokens,
                "model_used": model_used,
                "cost_usd": cost_usd,
            }
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            requests=1,
            tokens=total_tokens,
            cost_usd=cost_usd,
        )

        return FlashcardsGenerateResponse(
            session_id=session_id,
            deck_title=deck_output.deck_title,
            language=payload.language,
            cards=normalized_cards,
            usage=UsageMetrics(
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
                total_tokens=total_tokens,
                cost_usd=cost_usd,
                model_used=model_used,
            ),
        )
