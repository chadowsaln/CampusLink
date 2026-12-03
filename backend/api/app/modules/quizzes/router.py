"""FastAPI router for structured quizzes and flashcard generation."""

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
from app.modules.quizzes.schemas import (
    FlashcardsGenerateRequest,
    FlashcardsGenerateResponse,
    QuizGenerateRequest,
    QuizGenerateResponse,
)
from app.modules.quizzes.service import QuizService
from app.modules.rag.retriever import RagRetriever

router = APIRouter(prefix="/ai", tags=["Quizzes & Flashcards"])


def get_quiz_service(
    firebase: FirebaseAdminClient = Depends(get_firebase_client),
    quota_service: QuotaService = Depends(get_quota_service),
    ai_gateway: AiGatewayService = Depends(get_ai_gateway),
    retriever: RagRetriever = Depends(get_rag_retriever),
) -> QuizService:
    return QuizService(
        firebase=firebase,
        quota_service=quota_service,
        ai_gateway=ai_gateway,
        retriever=retriever,
    )


@router.post(
    "/quizzes/generate",
    response_model=QuizGenerateResponse,
    status_code=status.HTTP_200_OK,
    summary="Generate a schema-validated interactive quiz from a processed PDF document",
)
async def generate_quiz(
    payload: QuizGenerateRequest,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: QuizService = Depends(get_quiz_service),
) -> QuizGenerateResponse:
    return await service.generate_quiz(user_id=user.user_id, payload=payload)


@router.post(
    "/flashcards/generate",
    response_model=FlashcardsGenerateResponse,
    status_code=status.HTTP_200_OK,
    summary="Generate an active-recall flashcard deck from a processed PDF document",
)
async def generate_flashcards(
    payload: FlashcardsGenerateRequest,
    user: AuthenticatedUser = Depends(enforce_rate_limit),
    service: QuizService = Depends(get_quiz_service),
) -> FlashcardsGenerateResponse:
    return await service.generate_flashcards(user_id=user.user_id, payload=payload)
