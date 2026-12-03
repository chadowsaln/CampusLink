"""FastAPI router for document ingestion and processing status."""

from __future__ import annotations

from fastapi import APIRouter, Depends, Header, status

from app.core.config import Settings
from app.core.dependencies import (
    JobEnqueuer,
    get_app_settings,
    get_firebase_client,
    get_job_enqueuer,
    get_quota_service,
)
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.core.rate_limit import enforce_rate_limit
from app.core.security import AuthenticatedUser
from app.modules.documents.schemas import DocumentIngestResponse, DocumentStatusResponse
from app.modules.documents.service import DocumentService

router = APIRouter(prefix="/documents", tags=["Documents"])


def get_document_service(
    firebase: FirebaseAdminClient = Depends(get_firebase_client),
    quota_service: QuotaService = Depends(get_quota_service),
    job_enqueuer: JobEnqueuer = Depends(get_job_enqueuer),
    settings: Settings = Depends(get_app_settings),
) -> DocumentService:
    return DocumentService(
        firebase=firebase,
        quota_service=quota_service,
        job_enqueuer=job_enqueuer,
        settings=settings,
    )


@router.post(
    "/{document_id}/ingest",
    response_model=DocumentIngestResponse,
    status_code=status.HTTP_202_ACCEPTED,
    summary="Validate uploaded PDF in Firebase Storage and enqueue Firestore Vector(1536) ingestion",
)
async def ingest_document(
    document_id: str,
    x_idempotency_key: str | None = Header(default=None, alias="X-Idempotency-Key"),
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: DocumentService = Depends(get_document_service),
) -> DocumentIngestResponse:
    return await service.trigger_ingest(
        document_id=document_id,
        user_id=user.user_id,
        idempotency_key=x_idempotency_key,
    )


@router.get(
    "/{document_id}/status",
    response_model=DocumentStatusResponse,
    status_code=status.HTTP_200_OK,
    summary="Fetch PDF background processing status, page count, and indexed chunk count",
)
async def get_document_status(
    document_id: str,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: DocumentService = Depends(get_document_service),
) -> DocumentStatusResponse:
    return await service.get_status(
        document_id=document_id,
        user_id=user.user_id,
    )
