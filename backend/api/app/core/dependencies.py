"""FastAPI dependency providers for shared Firebase services and ARQ job queue."""

from __future__ import annotations

from typing import Any, Protocol
from uuid import uuid4

from fastapi import Depends, Request

from app.core.config import Settings, get_settings
from app.core.errors import ApiError
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.rag.retriever import RagRetriever


class JobEnqueuer(Protocol):
    async def enqueue_pdf_ingestion(
        self,
        *,
        document_id: str,
        user_id: str,
        idempotency_key: str | None = None,
    ) -> str: ...


class ArqJobEnqueuer:
    """Enqueues PDF ingestion jobs onto the configured ARQ Redis queue."""

    def __init__(self, arq_pool: Any | None, queue_name: str) -> None:
        self._pool = arq_pool
        self._queue_name = queue_name

    async def enqueue_pdf_ingestion(
        self,
        *,
        document_id: str,
        user_id: str,
        idempotency_key: str | None = None,
    ) -> str:
        if self._pool is None:
            raise ApiError(
                status_code=503,
                code="queue_unavailable",
                message="Background PDF processing queue (Redis/ARQ) is unavailable",
            )
        job_id = f"pdf-ingest:{idempotency_key}" if idempotency_key else f"pdf-ingest:{uuid4()}"
        job = await self._pool.enqueue_job(
            "process_pdf_document",
            document_id,
            user_id,
            _job_id=job_id,
            _queue_name=self._queue_name,
        )
        return str(job.job_id) if job is not None else job_id


def get_app_settings(request: Request) -> Settings:
    settings: Settings | None = getattr(request.app.state, "settings", None)
    return settings or get_settings()


def get_firebase_client(request: Request) -> FirebaseAdminClient:
    client: FirebaseAdminClient | None = getattr(request.app.state, "firebase", None)
    if client is None:
        client = FirebaseAdminClient(get_app_settings(request))
        request.app.state.firebase = client
    return client


def get_ai_gateway(request: Request) -> AiGatewayService:
    gateway: AiGatewayService | None = getattr(request.app.state, "ai_gateway", None)
    if gateway is None:
        gateway = AiGatewayService(get_app_settings(request))
        request.app.state.ai_gateway = gateway
    return gateway


def get_job_enqueuer(request: Request) -> JobEnqueuer:
    enqueuer: JobEnqueuer | None = getattr(request.app.state, "job_enqueuer", None)
    if enqueuer is None:
        arq_pool = getattr(request.app.state, "arq_pool", None)
        settings = get_app_settings(request)
        enqueuer = ArqJobEnqueuer(arq_pool=arq_pool, queue_name=settings.arq_queue_name)
        request.app.state.job_enqueuer = enqueuer
    return enqueuer


def get_quota_service(
    firebase: FirebaseAdminClient = Depends(get_firebase_client),
    settings: Settings = Depends(get_app_settings),
) -> QuotaService:
    return QuotaService(firebase=firebase, settings=settings)


def get_rag_retriever(
    firebase: FirebaseAdminClient = Depends(get_firebase_client),
    ai_gateway: AiGatewayService = Depends(get_ai_gateway),
    settings: Settings = Depends(get_app_settings),
) -> RagRetriever:
    return RagRetriever(firebase=firebase, ai_gateway=ai_gateway, settings=settings)
