"""ARQ Worker: Async PDF extraction, chunking, 1536-dim Firestore Vector storage, and FCM push."""

from __future__ import annotations

import logging
from typing import Any

from arq.connections import RedisSettings

from app.core.config import Settings, get_settings
from app.core.firebase_client import FirebaseAdminClient
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.rag.chunker import chunk_pages
from app.modules.rag.pdf_extractor import extract_pdf_pages

logger = logging.getLogger(__name__)


async def process_pdf_document(
    ctx: dict[str, Any],
    document_id: str,
    user_id: str,
) -> dict[str, Any]:
    """End-to-end async PDF ingestion job writing 1536-dim vectors into Cloud Firestore."""
    settings: Settings = ctx["settings"]
    firebase: FirebaseAdminClient = ctx["firebase"]
    ai_gateway: AiGatewayService = ctx["ai_gateway"]

    doc = await firebase.get_ai_document(document_id)
    if doc is None:
        logger.warning("Skipping PDF job: ai_document '%s' no longer exists", document_id)
        return {"document_id": document_id, "status": "skipped", "reason": "not_found"}

    if str(doc.get("user_id")) != user_id:
        logger.error("Ownership mismatch for document '%s' and user '%s'", document_id, user_id)
        return {"document_id": document_id, "status": "failed", "reason": "ownership_mismatch"}

    title = str(doc.get("title") or "Document")
    storage_path = str(doc["storage_path"])
    university_id = doc.get("university_id")

    await firebase.update_ai_document(
        document_id,
        {"status": "processing", "error_message": None},
    )

    try:
        pdf_bytes = await firebase.download_storage_bytes(storage_path=storage_path)

        pages, total_pages = extract_pdf_pages(pdf_bytes)
        if not pages:
            raise ValueError(
                "No extractable text was found in this PDF. Scanned image-only PDFs "
                "require OCR before ingestion."
            )

        chunks = chunk_pages(
            pages,
            target_tokens=settings.rag_chunk_target_tokens,
            overlap_tokens=settings.rag_chunk_overlap_tokens,
        )
        if not chunks:
            raise ValueError("Document produced zero chunks after text normalization.")

        # Idempotent re-ingestion: clear any stale chunks before inserting new embeddings
        await firebase.delete_document_chunks(document_id)

        batch_size = max(1, settings.rag_embedding_batch_size)
        total_embed_tokens = 0
        total_embed_cost = 0.0

        for start in range(0, len(chunks), batch_size):
            batch = chunks[start : start + batch_size]
            embed_result = await ai_gateway.create_embeddings([c.content for c in batch])
            total_embed_tokens += embed_result.prompt_tokens
            total_embed_cost += embed_result.cost_usd

            rows_to_insert: list[dict[str, Any]] = []
            for chunk, vector in zip(batch, embed_result.embeddings, strict=True):
                rows_to_insert.append(
                    {
                        "id": f"{document_id}_{chunk.chunk_index}",
                        "document_id": document_id,
                        "user_id": user_id,
                        "university_id": str(university_id) if university_id else None,
                        "chunk_index": chunk.chunk_index,
                        "page_number": chunk.page_number,
                        "content": chunk.content,
                        "token_count": chunk.token_count,
                        "metadata": chunk.metadata,
                        "embedding": vector,
                    }
                )
            await firebase.insert_document_chunks(rows_to_insert)

        await firebase.update_ai_document(
            document_id,
            {
                "status": "ready",
                "page_count": total_pages,
                "error_message": None,
            },
        )

        if total_embed_tokens > 0 or total_embed_cost > 0:
            await firebase.consume_ai_quota(
                user_id=user_id,
                requests=0,
                tokens=total_embed_tokens,
                pdf_uploads=0,
                quizzes=0,
                cost_usd=total_embed_cost,
            )

        await firebase.create_notification(
            {
                "user_id": user_id,
                "type": "ai_document_ready",
                "title": "Document ready for AI Tutor",
                "body": f"'{title}' ({total_pages} pages) is processed and ready for study.",
                "data": {
                    "document_id": document_id,
                    "page_count": total_pages,
                    "chunks_count": len(chunks),
                },
            }
        )

        logger.info(
            "Processed PDF '%s': pages=%d chunks=%d embed_tokens=%d cost=$%.6f",
            document_id,
            total_pages,
            len(chunks),
            total_embed_tokens,
            total_embed_cost,
        )
        return {
            "document_id": document_id,
            "status": "ready",
            "page_count": total_pages,
            "chunks_count": len(chunks),
            "embedding_tokens": total_embed_tokens,
            "embedding_cost_usd": round(total_embed_cost, 6),
        }

    except Exception as exc:  # noqa: BLE001
        error_msg = str(exc)[:500]
        logger.exception("Failed processing PDF '%s': %s", document_id, error_msg)
        await firebase.update_ai_document(
            document_id,
            {
                "status": "failed",
                "error_message": error_msg,
            },
        )
        try:
            await firebase.create_notification(
                {
                    "user_id": user_id,
                    "type": "ai_document_failed",
                    "title": "Document processing failed",
                    "body": f"Could not process '{title}': {error_msg}",
                    "data": {"document_id": document_id, "error": error_msg},
                }
            )
        except Exception:  # noqa: BLE001
            logger.exception("Failed creating failure notification for '%s'", document_id)
        return {"document_id": document_id, "status": "failed", "error_message": error_msg}


async def startup(ctx: dict[str, Any]) -> None:
    settings = get_settings()
    ctx["settings"] = settings
    ctx["firebase"] = FirebaseAdminClient(settings)
    ctx["ai_gateway"] = AiGatewayService(settings)


async def shutdown(ctx: dict[str, Any]) -> None:
    firebase: FirebaseAdminClient | None = ctx.get("firebase")
    ai_gateway: AiGatewayService | None = ctx.get("ai_gateway")
    if firebase is not None:
        await firebase.aclose()
    if ai_gateway is not None:
        await ai_gateway.aclose()


class WorkerSettings:
    """ARQ worker entrypoint (`arq app.workers.pdf_worker.WorkerSettings`)."""

    functions = [process_pdf_document]
    on_startup = startup
    on_shutdown = shutdown
    redis_settings = RedisSettings.from_dsn(get_settings().redis_url)
    queue_name = get_settings().arq_queue_name
    max_jobs = 8
    job_timeout = 300
    max_tries = 3
