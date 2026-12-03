"""Unit and integration tests for Firebase ID Token auth, rate limits, and Firestore daily quotas."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from httpx import ASGITransport, AsyncClient

from app.core.config import Settings
from app.core.errors import AuthError
from app.core.quotas import MB, PLAN_LIMITS
from app.core.rate_limit import RateLimiter
from app.core.security import FirebaseJwtVerifier
from app.main import create_app
from tests.conftest import (
    TEST_JWT_SECRET,
    TEST_PROJECT_ID,
    UNI_ID,
    USER_A_ID,
    USER_B_ID,
    FakeAiGatewayService,
    FakeFirebaseAdminClient,
    FakeJobEnqueuer,
    FakeRedis,
    build_sample_pdf_bytes,
    make_firebase_jwt,
)


def test_plan_tier_limits_match_canonical_contract() -> None:
    assert PLAN_LIMITS["free"].ai_requests_daily == 15
    assert PLAN_LIMITS["free"].pdf_uploads_daily == 2
    assert PLAN_LIMITS["free"].max_file_size_bytes == 15 * MB
    assert PLAN_LIMITS["free"].quizzes_daily == 3

    assert PLAN_LIMITS["student_plus"].ai_requests_daily == 150
    assert PLAN_LIMITS["student_plus"].pdf_uploads_daily == 20
    assert PLAN_LIMITS["student_plus"].max_file_size_bytes == 100 * MB
    assert PLAN_LIMITS["student_plus"].quizzes_daily == 30

    assert PLAN_LIMITS["university_enterprise"].ai_requests_daily == 300
    assert PLAN_LIMITS["university_enterprise"].pdf_uploads_daily == 50
    assert PLAN_LIMITS["university_enterprise"].max_file_size_bytes == 150 * MB
    assert PLAN_LIMITS["university_enterprise"].quizzes_daily == 60


def test_production_mode_rejects_hs256_test_tokens() -> None:
    prod_settings = Settings(
        app_env="production",
        firebase_project_id=TEST_PROJECT_ID,
        firebase_test_jwt_secret=TEST_JWT_SECRET,
    )
    verifier = FirebaseJwtVerifier(prod_settings)
    token = make_firebase_jwt(USER_A_ID)
    with pytest.raises(AuthError):
        verifier.verify_token(token)


@pytest.mark.asyncio
async def test_missing_or_invalid_firebase_jwt_returns_401(api_client: AsyncClient) -> None:
    resp = await api_client.get("/api/v1/quotas/me")
    assert resp.status_code == 401
    assert resp.json()["error"]["code"] == "unauthorized"

    # Expired Firebase ID token
    expired = make_firebase_jwt(USER_A_ID, expires_delta=timedelta(minutes=-5))
    resp = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {expired}"}
    )
    assert resp.status_code == 401

    # Wrong signature
    bad_sig = make_firebase_jwt(USER_A_ID, secret="wrong-secret-key-not-matching-server-0000")
    resp = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {bad_sig}"}
    )
    assert resp.status_code == 401

    # Wrong Firebase project audience
    bad_aud = make_firebase_jwt(USER_A_ID, project_id="other-firebase-project")
    resp = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {bad_aud}"}
    )
    assert resp.status_code == 401

    # Wrong issuer
    bad_iss = make_firebase_jwt(USER_A_ID, issuer="https://evil.example.com/campuslink-test")
    resp = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {bad_iss}"}
    )
    assert resp.status_code == 401


@pytest.mark.asyncio
async def test_quotas_me_returns_plan_limits_and_remaining(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
) -> None:
    await fake_firebase.consume_ai_quota(
        user_id=USER_A_ID,
        requests=4,
        tokens=3200,
        pdf_uploads=1,
        quizzes=1,
        cost_usd=0.00125,
    )

    token = make_firebase_jwt(USER_A_ID)
    resp = await api_client.get("/api/v1/quotas/me", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    body = resp.json()
    assert body["user_id"] == USER_A_ID
    assert body["plan_tier"] == "free"
    assert body["limits"]["ai_requests_daily"] == 15
    assert body["used"]["ai_requests_count"] == 4
    assert body["remaining"]["ai_requests"] == 11
    assert body["remaining"]["pdf_uploads"] == 1
    assert body["remaining"]["quizzes"] == 2

    token_plus = make_firebase_jwt(USER_B_ID)
    resp_plus = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {token_plus}"}
    )
    assert resp_plus.status_code == 200
    assert resp_plus.json()["plan_tier"] == "student_plus"
    assert resp_plus.json()["limits"]["ai_requests_daily"] == 150


@pytest.mark.asyncio
async def test_daily_ai_request_quota_blocks_at_limit(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
) -> None:
    await fake_firebase.consume_ai_quota(user_id=USER_A_ID, requests=15)

    token = make_firebase_jwt(USER_A_ID)
    resp = await api_client.post(
        "/api/v1/ai/explain",
        headers={"Authorization": f"Bearer {token}"},
        json={"topic": "Binary Search Trees", "language": "en", "level": "university"},
    )
    assert resp.status_code == 429
    err = resp.json()["error"]
    assert err["code"] == "quota_exceeded"
    assert err["details"]["quota_kind"] == "ai_requests"
    assert err["details"]["limit"] == 15


@pytest.mark.asyncio
async def test_pdf_size_and_daily_upload_quota_enforcement(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
) -> None:
    token = make_firebase_jwt(USER_A_ID)

    # 1. File larger than 15 MB for Free plan -> 413 file_too_large
    oversized_id = str(uuid4())
    fake_firebase.documents[oversized_id] = {
        "id": oversized_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Huge Textbook.pdf",
        "storage_path": f"ai-documents/{USER_A_ID}/{oversized_id}/huge.pdf",
        "file_size_bytes": 20 * MB,
        "status": "pending",
        "is_deleted": False,
    }
    resp = await api_client.post(
        f"/api/v1/documents/{oversized_id}/ingest",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 413
    assert resp.json()["error"]["code"] == "file_too_large"

    # 2. Daily PDF upload count exhausted (2/2) -> 429 quota_exceeded
    await fake_firebase.consume_ai_quota(user_id=USER_A_ID, pdf_uploads=2)
    normal_id = str(uuid4())
    storage_path = f"ai-documents/{USER_A_ID}/{normal_id}/lecture.pdf"
    fake_firebase.documents[normal_id] = {
        "id": normal_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Lecture 3.pdf",
        "storage_path": storage_path,
        "file_size_bytes": 2 * MB,
        "status": "pending",
        "is_deleted": False,
    }
    fake_firebase.storage_objects[storage_path] = build_sample_pdf_bytes(["Lecture 3 notes"])
    resp2 = await api_client.post(
        f"/api/v1/documents/{normal_id}/ingest",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp2.status_code == 429
    assert resp2.json()["error"]["code"] == "quota_exceeded"
    assert resp2.json()["error"]["details"]["quota_kind"] == "pdf_uploads"


@pytest.mark.asyncio
async def test_global_cost_circuit_breaker_returns_503(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
) -> None:
    today = datetime.now(UTC).date().isoformat()
    fake_firebase.quotas[(USER_B_ID, today)] = {
        "user_id": USER_B_ID,
        "quota_date": today,
        "ai_requests_count": 50,
        "ai_tokens_used": 500000,
        "pdf_uploads_count": 1,
        "quizzes_generated": 5,
        "estimated_cost_usd": 30.0,
    }

    token = make_firebase_jwt(USER_A_ID)
    resp = await api_client.post(
        "/api/v1/ai/explain",
        headers={"Authorization": f"Bearer {token}"},
        json={"topic": "Gradient Descent", "language": "en"},
    )
    assert resp.status_code == 503
    assert resp.json()["error"]["code"] == "ai_budget_circuit_open"


@pytest.mark.asyncio
async def test_rate_limiter_enforces_per_user_window() -> None:
    tight_settings = Settings(
        app_env="test",
        firebase_project_id=TEST_PROJECT_ID,
        firebase_test_jwt_secret=TEST_JWT_SECRET,
        rate_limit_user_per_minute=2,
        rate_limit_ip_per_minute=10,
    )
    app = create_app(tight_settings)
    app.state.firebase = FakeFirebaseAdminClient()
    app.state.ai_gateway = FakeAiGatewayService()
    app.state.job_enqueuer = FakeJobEnqueuer()
    app.state.redis = FakeRedis()
    app.state.rate_limiter = RateLimiter(redis_client=None, settings=tight_settings)

    token = make_firebase_jwt(USER_A_ID)
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        r1 = await client.get("/api/v1/quotas/me", headers={"Authorization": f"Bearer {token}"})
        r2 = await client.get("/api/v1/quotas/me", headers={"Authorization": f"Bearer {token}"})
        r3 = await client.get("/api/v1/quotas/me", headers={"Authorization": f"Bearer {token}"})

    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r3.status_code == 429
    assert r3.json()["error"]["code"] == "rate_limited"
    assert "retry-after" in r3.headers


@pytest.mark.asyncio
async def test_daily_quiz_quota_blocks_at_free_limit(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
) -> None:
    await fake_firebase.consume_ai_quota(user_id=USER_A_ID, requests=3, quizzes=3)

    doc_id = str(uuid4())
    fake_firebase.documents[doc_id] = {
        "id": doc_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Notes.pdf",
        "storage_path": f"ai-documents/{USER_A_ID}/{doc_id}/notes.pdf",
        "file_size_bytes": 1024,
        "status": "ready",
        "is_deleted": False,
    }

    token = make_firebase_jwt(USER_A_ID)
    resp = await api_client.post(
        "/api/v1/ai/quizzes/generate",
        headers={"Authorization": f"Bearer {token}"},
        json={"document_id": doc_id, "question_count": 3, "language": "en"},
    )
    assert resp.status_code == 429
    err = resp.json()["error"]
    assert err["code"] == "quota_exceeded"
    assert err["details"]["quota_kind"] == "quizzes"
    assert err["details"]["limit"] == 3
