"""CampusLink v2.0 FastAPI application entrypoint (Firebase Edition)."""

from __future__ import annotations

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any
from uuid import uuid4

import redis.asyncio as aioredis
from arq import create_pool
from arq.connections import RedisSettings
from fastapi import APIRouter, FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.core.config import Settings, get_settings
from app.core.errors import ApiError
from app.core.firebase_client import FirebaseAdminClient
from app.core.rate_limit import RateLimiter
from app.core.security import FirebaseJwtVerifier
from app.modules.ai_gateway.service import AiGatewayService
from app.modules.documents.router import router as documents_router
from app.modules.quizzes.router import router as quizzes_router
from app.modules.tutor.router import ai_tutor_router, quotas_router

logger = logging.getLogger(__name__)


def _error_payload(
    *,
    code: str,
    message: str,
    details: dict[str, Any] | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    return {
        "error": {
            "code": code,
            "message": message,
            "details": details or {},
            "request_id": request_id,
        }
    }


def create_app(settings: Settings | None = None) -> FastAPI:
    app_settings = settings or get_settings()

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        app.state.settings = app_settings
        app.state.jwt_verifier = FirebaseJwtVerifier(app_settings)

        if not hasattr(app.state, "firebase") or app.state.firebase is None:
            app.state.firebase = FirebaseAdminClient(app_settings)
        if not hasattr(app.state, "ai_gateway") or app.state.ai_gateway is None:
            app.state.ai_gateway = AiGatewayService(app_settings)

        redis_client: aioredis.Redis | None = getattr(app.state, "redis", None)
        arq_pool: Any | None = getattr(app.state, "arq_pool", None)

        if app_settings.app_env != "test":
            if redis_client is None:
                try:
                    redis_client = aioredis.from_url(
                        app_settings.redis_url,
                        decode_responses=True,
                    )
                    await redis_client.ping()
                    app.state.redis = redis_client
                except Exception as exc:  # noqa: BLE001
                    logger.warning("Redis connection unavailable at startup: %s", exc)
                    redis_client = None
                    app.state.redis = None

            if arq_pool is None:
                try:
                    arq_pool = await create_pool(
                        RedisSettings.from_dsn(app_settings.redis_url)
                    )
                    app.state.arq_pool = arq_pool
                except Exception as exc:  # noqa: BLE001
                    logger.warning("ARQ Redis pool unavailable at startup: %s", exc)
                    arq_pool = None
                    app.state.arq_pool = None

        if not hasattr(app.state, "rate_limiter") or app.state.rate_limiter is None:
            app.state.rate_limiter = RateLimiter(
                redis_client=getattr(app.state, "redis", None),
                settings=app_settings,
            )

        try:
            yield
        finally:
            firebase = getattr(app.state, "firebase", None)
            if firebase is not None and hasattr(firebase, "aclose"):
                await firebase.aclose()
            ai_gateway = getattr(app.state, "ai_gateway", None)
            if ai_gateway is not None and hasattr(ai_gateway, "aclose"):
                await ai_gateway.aclose()
            if redis_client is not None:
                await redis_client.aclose()
            if arq_pool is not None and hasattr(arq_pool, "close"):
                await arq_pool.close()

    app = FastAPI(
        title="CampusLink AI & RAG Backend (Firebase)",
        version=app_settings.app_version,
        description=(
            "FastAPI Modular Monolith powering CampusLink v2.0 AI Tutor, "
            "async PDF ingestion (ARQ + Redis), Firebase Auth, Cloud Firestore Vector(1536) RAG, "
            "Firebase Cloud Storage, and daily quota governance."
        ),
        lifespan=lifespan,
        docs_url="/docs" if app_settings.app_env != "production" else None,
        redoc_url="/redoc" if app_settings.app_env != "production" else None,
    )

    app.state.settings = app_settings
    app.state.jwt_verifier = FirebaseJwtVerifier(app_settings)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=app_settings.cors_origins,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type", "X-Idempotency-Key", "X-Request-ID"],
    )

    @app.middleware("http")
    async def attach_request_id(request: Request, call_next: Any) -> Any:
        request_id = request.headers.get("x-request-id") or str(uuid4())
        request.state.request_id = request_id
        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id
        return response

    @app.exception_handler(ApiError)
    async def handle_api_error(request: Request, exc: ApiError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content=_error_payload(
                code=exc.code,
                message=exc.message,
                details=exc.details,
                request_id=getattr(request.state, "request_id", None),
            ),
            headers=exc.headers,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        return JSONResponse(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            content=_error_payload(
                code="validation_error",
                message="Request validation failed",
                details={"errors": exc.errors()},
                request_id=getattr(request.state, "request_id", None),
            ),
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(request: Request, exc: Exception) -> JSONResponse:
        logger.exception("Unhandled exception on %s %s", request.method, request.url.path)
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content=_error_payload(
                code="internal_server_error",
                message="An unexpected internal server error occurred",
                request_id=getattr(request.state, "request_id", None),
            ),
        )

    api_v1 = APIRouter(prefix="/api/v1")

    @api_v1.get("/health", tags=["Health"], summary="Check FastAPI and Redis readiness")
    async def health_check(request: Request) -> JSONResponse:
        redis_status = "unavailable"
        redis_client = getattr(request.app.state, "redis", None)
        if redis_client is not None:
            try:
                pong = await redis_client.ping()
                redis_status = "ok" if pong else "unavailable"
            except Exception:  # noqa: BLE001
                redis_status = "error"

        healthy = redis_status == "ok" or app_settings.app_env == "test"
        code = status.HTTP_200_OK if healthy else status.HTTP_503_SERVICE_UNAVAILABLE
        return JSONResponse(
            status_code=code,
            content={
                "status": "ok" if healthy else "degraded",
                "service": "campuslink-ai-api",
                "backend": "firebase",
                "version": app_settings.app_version,
                "redis": redis_status,
            },
        )

    api_v1.include_router(documents_router)
    api_v1.include_router(ai_tutor_router)
    api_v1.include_router(quizzes_router)
    api_v1.include_router(quotas_router)
    app.include_router(api_v1)

    return app


app = create_app()
