"""Daily plan tier limits, Firestore transactional quota enforcement, and spend circuit breaker."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Any

from app.core.config import Settings
from app.core.errors import CircuitBreakerOpenError, FileTooLargeError, QuotaExceededError
from app.core.firebase_client import FirebaseAdminClient

MB = 1024 * 1024


@dataclass(frozen=True, slots=True)
class PlanLimits:
    plan_tier: str
    ai_requests_daily: int
    pdf_uploads_daily: int
    max_file_size_bytes: int
    quizzes_daily: int


PLAN_LIMITS: dict[str, PlanLimits] = {
    "free": PlanLimits(
        plan_tier="free",
        ai_requests_daily=15,
        pdf_uploads_daily=2,
        max_file_size_bytes=15 * MB,
        quizzes_daily=3,
    ),
    "student_plus": PlanLimits(
        plan_tier="student_plus",
        ai_requests_daily=150,
        pdf_uploads_daily=20,
        max_file_size_bytes=100 * MB,
        quizzes_daily=30,
    ),
    "university_enterprise": PlanLimits(
        plan_tier="university_enterprise",
        ai_requests_daily=300,
        pdf_uploads_daily=50,
        max_file_size_bytes=150 * MB,
        quizzes_daily=60,
    ),
}


def get_plan_limits(plan_tier: str | None) -> PlanLimits:
    return PLAN_LIMITS.get(plan_tier or "free", PLAN_LIMITS["free"])


def current_utc_quota_window() -> tuple[str, str]:
    now = datetime.now(UTC)
    quota_date = now.date()
    next_midnight = datetime(
        year=quota_date.year,
        month=quota_date.month,
        day=quota_date.day,
        tzinfo=UTC,
    ) + timedelta(days=1)
    return quota_date.isoformat(), next_midnight.isoformat().replace("+00:00", "Z")


class QuotaService:
    """Checks plan quotas, enforces FinOps daily cap, and atomically records usage in Firestore."""

    def __init__(self, firebase: FirebaseAdminClient, settings: Settings) -> None:
        self._firebase = firebase
        self._settings = settings

    async def get_user_quota_snapshot(self, user_id: str) -> dict[str, Any]:
        quota_date, resets_at = current_utc_quota_window()
        profile = await self._firebase.get_profile(user_id)
        plan_tier = str((profile or {}).get("plan_tier") or "free")
        limits = get_plan_limits(plan_tier)

        usage_row = await self._firebase.get_daily_quota(user_id, quota_date) or {}
        ai_requests_count = int(usage_row.get("ai_requests_count") or 0)
        ai_tokens_used = int(usage_row.get("ai_tokens_used") or 0)
        pdf_uploads_count = int(usage_row.get("pdf_uploads_count") or 0)
        quizzes_generated = int(usage_row.get("quizzes_generated") or 0)
        estimated_cost_usd = float(usage_row.get("estimated_cost_usd") or 0.0)

        return {
            "user_id": user_id,
            "university_id": (profile or {}).get("university_id"),
            "plan_tier": limits.plan_tier,
            "quota_date": quota_date,
            "resets_at": resets_at,
            "limits": {
                "ai_requests_daily": limits.ai_requests_daily,
                "pdf_uploads_daily": limits.pdf_uploads_daily,
                "max_file_size_bytes": limits.max_file_size_bytes,
                "quizzes_daily": limits.quizzes_daily,
            },
            "used": {
                "ai_requests_count": ai_requests_count,
                "ai_tokens_used": ai_tokens_used,
                "pdf_uploads_count": pdf_uploads_count,
                "quizzes_generated": quizzes_generated,
                "estimated_cost_usd": round(estimated_cost_usd, 6),
            },
            "remaining": {
                "ai_requests": max(0, limits.ai_requests_daily - ai_requests_count),
                "pdf_uploads": max(0, limits.pdf_uploads_daily - pdf_uploads_count),
                "quizzes": max(0, limits.quizzes_daily - quizzes_generated),
            },
        }

    async def assert_global_budget_available(self) -> None:
        if self._settings.daily_global_cost_cap_usd <= 0:
            return
        quota_date, _ = current_utc_quota_window()
        global_spend = await self._firebase.get_daily_global_cost_usd(quota_date)
        if global_spend >= self._settings.daily_global_cost_cap_usd:
            raise CircuitBreakerOpenError()

    async def check_ai_request_quota(
        self,
        user_id: str,
        *,
        require_quiz_quota: bool = False,
    ) -> dict[str, Any]:
        await self.assert_global_budget_available()
        snapshot = await self.get_user_quota_snapshot(user_id)

        used_req = snapshot["used"]["ai_requests_count"]
        limit_req = snapshot["limits"]["ai_requests_daily"]
        if used_req >= limit_req:
            raise QuotaExceededError(
                quota_kind="ai_requests",
                plan_tier=snapshot["plan_tier"],
                used=used_req,
                limit=limit_req,
                resets_at=snapshot["resets_at"],
            )

        if require_quiz_quota:
            used_quiz = snapshot["used"]["quizzes_generated"]
            limit_quiz = snapshot["limits"]["quizzes_daily"]
            if used_quiz >= limit_quiz:
                raise QuotaExceededError(
                    quota_kind="quizzes",
                    plan_tier=snapshot["plan_tier"],
                    used=used_quiz,
                    limit=limit_quiz,
                    resets_at=snapshot["resets_at"],
                )

        return snapshot

    async def check_pdf_upload_quota(
        self,
        user_id: str,
        *,
        file_size_bytes: int,
    ) -> dict[str, Any]:
        await self.assert_global_budget_available()
        snapshot = await self.get_user_quota_snapshot(user_id)

        max_bytes = snapshot["limits"]["max_file_size_bytes"]
        if file_size_bytes > max_bytes:
            raise FileTooLargeError(
                message=(
                    f"PDF file size ({file_size_bytes} bytes) exceeds the "
                    f"{max_bytes // MB} MB limit for plan '{snapshot['plan_tier']}'."
                ),
                details={
                    "file_size_bytes": file_size_bytes,
                    "max_file_size_bytes": max_bytes,
                    "plan_tier": snapshot["plan_tier"],
                },
            )

        used_pdfs = snapshot["used"]["pdf_uploads_count"]
        limit_pdfs = snapshot["limits"]["pdf_uploads_daily"]
        if used_pdfs >= limit_pdfs:
            raise QuotaExceededError(
                quota_kind="pdf_uploads",
                plan_tier=snapshot["plan_tier"],
                used=used_pdfs,
                limit=limit_pdfs,
                resets_at=snapshot["resets_at"],
            )

        return snapshot

    async def record_usage(
        self,
        *,
        user_id: str,
        requests: int = 0,
        tokens: int = 0,
        pdf_uploads: int = 0,
        quizzes: int = 0,
        cost_usd: float = 0.0,
    ) -> dict[str, Any]:
        return await self._firebase.consume_ai_quota(
            user_id=user_id,
            requests=requests,
            tokens=tokens,
            pdf_uploads=pdf_uploads,
            quizzes=quizzes,
            cost_usd=cost_usd,
        )
