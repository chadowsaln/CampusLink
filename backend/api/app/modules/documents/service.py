"""Business logic for verifying PDF ownership, magic bytes, quotas, and queueing ARQ jobs."""

from __future__ import annotations

from app.core.config import Settings
from app.core.dependencies import JobEnqueuer
from app.core.errors import ForbiddenError, InvalidFileTypeError, NotFoundError
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.modules.documents.schemas import DocumentIngestResponse, DocumentStatusResponse
from app.modules.rag.pdf_extractor import is_valid_pdf_bytes


class DocumentService:
    def __init__(
        self,
        *,
        firebase: FirebaseAdminClient,
        quota_service: QuotaService,
        job_enqueuer: JobEnqueuer,
        settings: Settings,
    ) -> None:
        self._firebase = firebase
        self._quota_service = quota_service
        self._job_enqueuer = job_enqueuer
        self._settings = settings

    async def trigger_ingest(
        self,
        *,
        document_id: str,
        user_id: str,
        idempotency_key: str | None = None,
    ) -> DocumentIngestResponse:
        doc = await self._firebase.get_ai_document(document_id)
        if doc is None:
            raise NotFoundError(f"AI document '{document_id}' was not found")

        if str(doc.get("user_id")) != user_id:
            raise ForbiddenError("Only the owner of an AI document may trigger ingestion")

        file_size_bytes = int(doc.get("file_size_bytes") or 0)
        await self._quota_service.check_pdf_upload_quota(
            user_id,
            file_size_bytes=file_size_bytes,
        )

        # Verify actual file exists in Firebase Storage and inspect real PDF magic bytes
        storage_path = str(doc["storage_path"])
        head_bytes = await self._firebase.download_storage_bytes(
            storage_path=storage_path,
            byte_range=(0, 1023),
        )
        if not is_valid_pdf_bytes(head_bytes):
            await self._firebase.update_ai_document(
                document_id,
                {
                    "status": "failed",
                    "error_message": "Invalid file type: missing PDF magic bytes (%PDF-).",
                },
            )
            raise InvalidFileTypeError(
                "Uploaded object failed PDF magic-bytes verification (%PDF-)."
            )

        await self._firebase.update_ai_document(
            document_id,
            {"status": "processing", "error_message": None},
        )

        await self._quota_service.record_usage(
            user_id=user_id,
            pdf_uploads=1,
        )

        job_id = await self._job_enqueuer.enqueue_pdf_ingestion(
            document_id=document_id,
            user_id=user_id,
            idempotency_key=idempotency_key,
        )

        return DocumentIngestResponse(
            document_id=document_id,
            status="processing",
            job_id=job_id,
        )

    async def get_status(
        self,
        *,
        document_id: str,
        user_id: str,
    ) -> DocumentStatusResponse:
        doc = await self._firebase.get_ai_document(document_id)
        if doc is None:
            raise NotFoundError(f"AI document '{document_id}' was not found")

        is_owner = str(doc.get("user_id")) == user_id
        if not is_owner:
            allowed = await self._firebase.can_access_ai_document(document_id, user_id)
            if not allowed:
                raise ForbiddenError("You do not have access to this AI document")

        chunks_count = await self._firebase.count_document_chunks(document_id)
        page_count = doc.get("page_count")

        return DocumentStatusResponse(
            document_id=document_id,
            status=doc["status"],
            page_count=int(page_count) if page_count is not None else None,
            chunks_count=chunks_count,
            error_message=doc.get("error_message"),
        )
