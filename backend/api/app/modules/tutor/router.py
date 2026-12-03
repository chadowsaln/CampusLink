"""FastAPI routers for AI Tutor endpoints (/ai/summarize, /ai/explain, /ai/chat) and /quotas/me."""

from __future__ import annotations

from fastapi import APIRouter, Depends, status

from app.core.dependencies import (
    get_ai_gateway,
    get_firebase_client,
    get_quota_service,
    get_rag_retriever,
)
from app.core.firebase_client import FirebaseAdminClient
from app.core.quotas import QuotaService
from app.core.rate_limit import enforce_rate_limit
from app.core.security import AuthenticatedUser
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.rag.retriever import RagRetriever
from app.modules.tutor.schemas import (
    ChatRequest,
    ChatResponse,
    ExplainRequest,
    ExplainResponse,
    QuotaMeResponse,
    SummarizeRequest,
    SummarizeResponse,
)
from app.modules.tutor.service import TutorService

ai_tutor_router = APIRouter(prefix="/ai", tags=["AI Tutor"])
quotas_router = APIRouter(prefix="/quotas", tags=["Quotas"])


def get_tutor_service(
    firebase: FirebaseAdminClient = Depends(get_firebase_client),
    quota_service: QuotaService = Depends(get_quota_service),
    ai_gateway: AiGatewayService = Depends(get_ai_gateway),
    retriever: RagRetriever = Depends(get_rag_retriever),
) -> TutorService:
    return TutorService(
        firebase=firebase,
        quota_service=quota_service,
        ai_gateway=ai_gateway,
        retriever=retriever,
    )


@ai_tutor_router.post(
    "/summarize",
    response_model=SummarizeResponse,
    status_code=status.HTTP_200_OK,
    summary="Summarize a processed PDF document or raw study text with page citations",
)
async def summarize_content(
    payload: SummarizeRequest,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: TutorService = Depends(get_tutor_service),
) -> SummarizeResponse:
    return await service.summarize(user_id=user.user_id, payload=payload)


@ai_tutor_router.post(
    "/explain",
    response_model=ExplainResponse,
    status_code=status.HTTP_200_OK,
    summary="Explain an academic concept with optional grounded RAG document context",
)
async def explain_concept(
    payload: ExplainRequest,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: TutorService = Depends(get_tutor_service),
) -> ExplainResponse:
    return await service.explain(user_id=user.user_id, payload=payload)


@ai_tutor_router.post(
    "/chat",
    response_model=ChatResponse,
    status_code=status.HTTP_200_OK,
    summary="Conversational RAG Q&A grounded in Firestore vector chunks with page citations",
)
async def rag_chat(
    payload: ChatRequest,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: TutorService = Depends(get_tutor_service),
) -> ChatResponse:
    return await service.chat(user_id=user.user_id, payload=payload)


@quotas_router.get(
    "/me",
    response_model=QuotaMeResponse,
    status_code=status.HTTP_200_OK,
    summary="Retrieve authenticated student's daily AI quota usage and remaining allowance",
)
async def get_my_quota(
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: TutorService = Depends(get_tutor_service),
) -> QuotaMeResponse:
    return await service.get_my_quota(user.user_id)
