"""Unified error envelope and domain exception hierarchy."""

from __future__ import annotations

from typing import Any

from fastapi import status


class ApiError(Exception):
    """Base structured HTTP API exception rendered in canonical CampusLink error format."""

    def __init__(
        self,
        *,
        status_code: int,
        code: str,
        message: str,
        details: dict[str, Any] | None = None,
        headers: dict[str, str] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.details = details or {}
        self.headers = headers or {}


class AuthError(ApiError):
    def __init__(self, message: str = "Invalid or expired authentication token") -> None:
        super().__init__(
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="unauthorized",
            message=message,
            headers={"WWW-Authenticate": "Bearer"},
        )


class ForbiddenError(ApiError):
    def __init__(self, message: str = "You do not have permission to access this resource") -> None:
        super().__init__(
            status_code=status.HTTP_403_FORBIDDEN,
            code="forbidden",
            message=message,
        )


class NotFoundError(ApiError):
    def __init__(self, message: str = "Requested resource was not found") -> None:
        super().__init__(
            status_code=status.HTTP_404_NOT_FOUND,
            code="not_found",
            message=message,
        )


class ValidationApiError(ApiError):
    def __init__(self, message: str, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            code="validation_error",
            message=message,
            details=details,
        )


class FileTooLargeError(ApiError):
    def __init__(self, message: str, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            status_code=getattr(status, "HTTP_413_CONTENT_TOO_LARGE", 413),
            code="file_too_large",
            message=message,
            details=details,
        )


class InvalidFileTypeError(ApiError):
    def __init__(self, message: str = "Uploaded file is not a valid PDF document") -> None:
        super().__init__(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            code="invalid_file_type",
            message=message,
        )


class RateLimitError(ApiError):
    def __init__(self, retry_after_seconds: int, scope: str = "user") -> None:
        super().__init__(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            code="rate_limited",
            message=f"Rate limit exceeded ({scope}). Please retry after {retry_after_seconds}s.",
            details={"scope": scope, "retry_after_seconds": retry_after_seconds},
            headers={"Retry-After": str(retry_after_seconds)},
        )


class QuotaExceededError(ApiError):
    def __init__(
        self,
        *,
        quota_kind: str,
        plan_tier: str,
        used: int,
        limit: int,
        resets_at: str,
    ) -> None:
        super().__init__(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            code="quota_exceeded",
            message=(
                f"Daily {quota_kind} limit reached for plan '{plan_tier}' ({used}/{limit}). "
                "Upgrade to Student Plus or wait until UTC midnight reset."
            ),
            details={
                "quota_kind": quota_kind,
                "plan_tier": plan_tier,
                "used": used,
                "limit": limit,
                "resets_at": resets_at,
            },
        )


class CircuitBreakerOpenError(ApiError):
    def __init__(self) -> None:
        super().__init__(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            code="ai_budget_circuit_open",
            message="AI service is temporarily paused because the daily budget cap was reached.",
        )


class UpstreamAiError(ApiError):
    def __init__(self, message: str = "Upstream AI provider request failed") -> None:
        super().__init__(
            status_code=status.HTTP_502_BAD_GATEWAY,
            code="upstream_ai_error",
            message=message,
        )
