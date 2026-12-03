"""Semantic retrieval over Cloud Firestore Vector Search (1536-dim COSINE)."""

from __future__ import annotations

from dataclasses import dataclass

from app.core.config import Settings
from app.core.errors import ForbiddenError, NotFoundError, ValidationApiError
from app.core.firebase_client import FirebaseAdminClient
from app.modules.ai_gateway.service import AiGatewayService


@dataclass(frozen=True, slots=True)
class RetrievedChunk:
    chunk_id: str
    document_id: str
    chunk_index: int
    page_number: int | None
    content: str
    token_count: int
    similarity: float

    def to_citation(self) -> dict[str, object]:
        excerpt = self.content.strip().replace("\n", " ")
        if len(excerpt) > 220:
            excerpt = excerpt[:217].rstrip() + "..."
        return {
            "chunk_id": self.chunk_id,
            "document_id": self.document_id,
            "page_number": self.page_number,
            "excerpt": excerpt,
        }


class RagRetriever:
    """Enforces document permissions and executes Firestore Vector Search or ordered chunk reads."""

    def __init__(
        self,
        *,
        firebase: FirebaseAdminClient,
        ai_gateway: AiGatewayService,
        settings: Settings,
    ) -> None:
        self._firebase = firebase
        self._ai_gateway = ai_gateway
        self._settings = settings

    async def assert_document_ready_and_accessible(
        self,
        *,
        document_id: str,
        user_id: str,
    ) -> dict[str, object]:
        doc = await self._firebase.get_ai_document(document_id)
        if doc is None:
            raise NotFoundError(f"AI document '{document_id}' was not found")

        is_owner = str(doc.get("user_id")) == user_id
        if not is_owner:
            allowed = await self._firebase.can_access_ai_document(document_id, user_id)
            if not allowed:
                raise ForbiddenError("You do not have access to this AI document")

        doc_status = str(doc.get("status") or "pending")
        if doc_status != "ready":
            raise ValidationApiError(
                message=(
                    f"Document '{document_id}' is not ready for AI operations "
                    f"(current status: '{doc_status}')."
                ),
                details={"document_id": document_id, "status": doc_status},
            )
        return doc

    async def get_ordered_chunks(
        self,
        *,
        document_id: str,
        user_id: str,
        max_chunks: int = 24,
    ) -> tuple[dict[str, object], list[RetrievedChunk]]:
        doc = await self.assert_document_ready_and_accessible(
            document_id=document_id,
            user_id=user_id,
        )
        rows = await self._firebase.get_document_chunks(document_id, limit=max_chunks)
        chunks = [
            RetrievedChunk(
                chunk_id=str(row["id"]),
                document_id=str(row["document_id"]),
                chunk_index=int(row["chunk_index"]),
                page_number=int(row["page_number"]) if row.get("page_number") is not None else None,
                content=str(row["content"]),
                token_count=int(row.get("token_count") or 0),
                similarity=1.0,
            )
            for row in rows
        ]
        return doc, chunks

    async def semantic_search(
        self,
        *,
        query: str,
        document_ids: list[str],
        user_id: str,
        match_threshold: float | None = None,
        match_count: int | None = None,
    ) -> tuple[list[RetrievedChunk], int, float]:
        """Returns (chunks, embedding_tokens, embedding_cost_usd)."""
        if not document_ids:
            return [], 0, 0.0

        for doc_id in document_ids:
            await self.assert_document_ready_and_accessible(
                document_id=doc_id,
                user_id=user_id,
            )

        embed_result = await self._ai_gateway.create_embeddings([query])
        query_vector = embed_result.embeddings[0]

        rows = await self._firebase.match_ai_document_chunks(
            query_embedding=query_vector,
            target_document_ids=document_ids,
            user_id=user_id,
            match_threshold=(
                match_threshold
                if match_threshold is not None
                else self._settings.rag_default_match_threshold
            ),
            match_count=match_count or self._settings.rag_default_match_count,
        )

        chunks = [
            RetrievedChunk(
                chunk_id=str(row["id"]),
                document_id=str(row["document_id"]),
                chunk_index=int(row["chunk_index"]),
                page_number=int(row["page_number"]) if row.get("page_number") is not None else None,
                content=str(row["content"]),
                token_count=int(row.get("token_count") or 0),
                similarity=float(row.get("similarity") or 0.0),
            )
            for row in rows
        ]
        return chunks, embed_result.prompt_tokens, embed_result.cost_usd
