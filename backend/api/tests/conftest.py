"""Shared pytest fixtures and deterministic in-memory fakes for Firebase, AI Gateway, and ARQ."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta
from typing import Any
from uuid import uuid4

import jwt
import pytest
from httpx import ASGITransport, AsyncClient

try:
    import fitz
except ImportError:  # pragma: no cover
    fitz = None

from app.core.config import Settings
from app.core.errors import ApiError
from app.core.rate_limit import RateLimiter
from app.main import create_app
from app.modules.ai_gateway.models import ChatCompletionResult, EmbeddingResult, calculate_cost_usd

TEST_PROJECT_ID = "campuslink-test"
TEST_JWT_SECRET = "test-campuslink-firebase-jwt-secret-key-32bytes"
USER_A_ID = "fbUidStudentFree000000000001"
USER_B_ID = "fbUidStudentPlus000000000002"
UNI_ID = "11111111-1111-4111-8111-111111111101"
COURSE_ID = "44444444-4444-4444-8444-444444444401"


def make_firebase_jwt(
    user_id: str = USER_A_ID,
    *,
    email: str = "student@gmail.com",
    role: str = "student",
    university_id: str = UNI_ID,
    project_id: str = TEST_PROJECT_ID,
    issuer: str | None = None,
    secret: str = TEST_JWT_SECRET,
    expires_delta: timedelta = timedelta(hours=1),
) -> str:
    now = datetime.now(UTC)
    payload = {
        "sub": user_id,
        "user_id": user_id,
        "email": email,
        "email_verified": True,
        "role": role,
        "university_id": university_id,
        "aud": project_id,
        "iss": issuer or f"https://securetoken.google.com/{project_id}",
        "auth_time": int(now.timestamp()),
        "iat": int(now.timestamp()),
        "exp": int((now + expires_delta).timestamp()),
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def build_sample_pdf_bytes(pages_text: list[str]) -> bytes:
    """Create a real valid multi-page PDF binary in memory (PyMuPDF or minimal PDF 1.4 writer)."""
    if fitz is not None:
        doc = fitz.open()
        try:
            for text in pages_text:
                page = doc.new_page()
                page.insert_text((72, 72), text, fontsize=11)
            return doc.tobytes()
        finally:
            doc.close()

    objects: list[bytes] = []

    def add_obj(body: bytes) -> int:
        objects.append(body)
        return len(objects)

    font_obj = add_obj(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    pages_placeholder_idx = add_obj(b"")
    page_ids: list[int] = []

    for text in pages_text:
        lines = [line.strip() for line in text.splitlines() if line.strip()] or [" "]
        stream_ops = ["BT", "/F1 11 Tf", "72 740 Td", "14 TL"]
        for i, line in enumerate(lines):
            escaped = line.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
            if i == 0:
                stream_ops.append(f"({escaped}) Tj")
            else:
                stream_ops.append(f"T* ({escaped}) Tj")
        stream_ops.append("ET")
        stream_bytes = "\n".join(stream_ops).encode("latin-1", errors="replace")
        content_obj = add_obj(
            f"<< /Length {len(stream_bytes)} >>\nstream\n".encode("ascii")
            + stream_bytes
            + b"\nendstream"
        )
        page_obj = add_obj(
            (
                f"<< /Type /Page /Parent {pages_placeholder_idx} 0 R "
                f"/MediaBox [0 0 612 792] /Resources << /Font << /F1 {font_obj} 0 R >> >> "
                f"/Contents {content_obj} 0 R >>"
            ).encode("ascii")
        )
        page_ids.append(page_obj)

    kids = " ".join(f"{pid} 0 R" for pid in page_ids)
    objects[pages_placeholder_idx - 1] = (
        f"<< /Type /Pages /Kids [{kids}] /Count {len(page_ids)} >>".encode("ascii")
    )
    catalog_obj = add_obj(f"<< /Type /Catalog /Pages {pages_placeholder_idx} 0 R >>".encode("ascii"))

    out = bytearray(b"%PDF-1.4\n")
    offsets: list[int] = [0]
    for obj_num, body in enumerate(objects, start=1):
        offsets.append(len(out))
        out.extend(f"{obj_num} 0 obj\n".encode("ascii"))
        out.extend(body)
        out.extend(b"\nendobj\n")

    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objects) + 1}\n".encode("ascii"))
    out.extend(b"0000000000 65535 f \n")
    for off in offsets[1:]:
        out.extend(f"{off:010d} 00000 n \n".encode("ascii"))
    out.extend(
        (
            f"trailer\n<< /Size {len(objects) + 1} /Root {catalog_obj} 0 R >>\n"
            f"startxref\n{xref_pos}\n%%EOF\n"
        ).encode("ascii")
    )
    return bytes(out)


class FakeRedis:
    async def ping(self) -> bool:
        return True

    async def aclose(self) -> None:
        return None


class FakeJobEnqueuer:
    def __init__(self) -> None:
        self.enqueued: list[dict[str, Any]] = []

    async def enqueue_pdf_ingestion(
        self,
        *,
        document_id: str,
        user_id: str,
        idempotency_key: str | None = None,
    ) -> str:
        job_id = f"test-job:{idempotency_key or len(self.enqueued) + 1}"
        self.enqueued.append(
            {
                "job_id": job_id,
                "document_id": document_id,
                "user_id": user_id,
                "idempotency_key": idempotency_key,
            }
        )
        return job_id


class FakeFirebaseAdminClient:
    """In-memory fake matching FirebaseAdminClient's Firestore, Vector Search, and Storage API."""

    def __init__(self) -> None:
        self.profiles: dict[str, dict[str, Any]] = {
            USER_A_ID: {
                "id": USER_A_ID,
                "university_id": UNI_ID,
                "role": "student",
                "plan_tier": "free",
                "preferred_locale": "ar",
                "fcm_tokens": [],
                "is_deleted": False,
            },
            USER_B_ID: {
                "id": USER_B_ID,
                "university_id": UNI_ID,
                "role": "student",
                "plan_tier": "student_plus",
                "preferred_locale": "en",
                "fcm_tokens": [],
                "is_deleted": False,
            },
        }
        self.quotas: dict[tuple[str, str], dict[str, Any]] = {}
        self.documents: dict[str, dict[str, Any]] = {}
        self.chunks: dict[str, list[dict[str, Any]]] = {}
        self.storage_objects: dict[str, bytes] = {}
        self.sessions: dict[str, dict[str, Any]] = {}
        self.messages: list[dict[str, Any]] = []
        self.notifications: list[dict[str, Any]] = []

    async def aclose(self) -> None:
        return None

    def _normalize_path(self, storage_path: str) -> str:
        clean = storage_path.lstrip("/")
        if not clean.startswith("ai-documents/"):
            return f"ai-documents/{clean}"
        return clean

    async def get_profile(self, user_id: str) -> dict[str, Any] | None:
        return self.profiles.get(user_id)

    async def get_daily_quota(self, user_id: str, quota_date_iso: str) -> dict[str, Any] | None:
        return self.quotas.get((user_id, quota_date_iso))

    async def get_daily_global_cost_usd(self, quota_date_iso: str) -> float:
        return sum(
            float(row.get("estimated_cost_usd") or 0.0)
            for (_, qdate), row in self.quotas.items()
            if qdate == quota_date_iso
        )

    async def consume_ai_quota(
        self,
        *,
        user_id: str,
        requests: int = 0,
        tokens: int = 0,
        pdf_uploads: int = 0,
        quizzes: int = 0,
        cost_usd: float = 0.0,
    ) -> dict[str, Any]:
        today = datetime.now(UTC).date().isoformat()
        key = (user_id, today)
        row = self.quotas.setdefault(
            key,
            {
                "id": f"{user_id}_{today}",
                "user_id": user_id,
                "quota_date": today,
                "ai_requests_count": 0,
                "ai_tokens_used": 0,
                "pdf_uploads_count": 0,
                "quizzes_generated": 0,
                "estimated_cost_usd": 0.0,
            },
        )
        row["ai_requests_count"] += requests
        row["ai_tokens_used"] += tokens
        row["pdf_uploads_count"] += pdf_uploads
        row["quizzes_generated"] += quizzes
        row["estimated_cost_usd"] = round(float(row["estimated_cost_usd"]) + cost_usd, 6)
        return dict(row)

    async def get_ai_document(self, document_id: str) -> dict[str, Any] | None:
        doc = self.documents.get(document_id)
        if doc is None or doc.get("is_deleted"):
            return None
        return dict(doc)

    async def can_access_ai_document(self, document_id: str, user_id: str) -> bool:
        doc = self.documents.get(document_id)
        if doc is None or doc.get("is_deleted"):
            return False
        return str(doc.get("user_id")) == user_id

    async def update_ai_document(
        self, document_id: str, patch: dict[str, Any]
    ) -> dict[str, Any] | None:
        doc = self.documents.get(document_id)
        if doc is None:
            return None
        doc.update(patch)
        return dict(doc)

    async def delete_document_chunks(self, document_id: str) -> None:
        self.chunks[document_id] = []

    async def insert_document_chunks(self, chunks: list[dict[str, Any]]) -> None:
        for item in chunks:
            doc_id = str(item["document_id"])
            stored = {"id": str(item.get("id") or uuid4()), **item}
            self.chunks.setdefault(doc_id, []).append(stored)

    async def count_document_chunks(self, document_id: str) -> int:
        return len(self.chunks.get(document_id, []))

    async def get_document_chunks(
        self, document_id: str, *, limit: int = 40
    ) -> list[dict[str, Any]]:
        rows = sorted(
            self.chunks.get(document_id, []),
            key=lambda r: int(r["chunk_index"]),
        )
        return [dict(r) for r in rows[:limit]]

    async def match_ai_document_chunks(
        self,
        *,
        query_embedding: list[float],
        target_document_ids: list[str],
        user_id: str,
        match_threshold: float = 0.30,
        match_count: int = 8,
    ) -> list[dict[str, Any]]:
        assert len(query_embedding) == 1536
        matches: list[dict[str, Any]] = []
        for doc_id in target_document_ids:
            if not await self.can_access_ai_document(doc_id, user_id):
                continue
            for row in self.chunks.get(doc_id, []):
                matches.append({**row, "similarity": 0.92})
        return matches[:match_count]

    async def download_storage_bytes(
        self,
        *,
        storage_path: str,
        byte_range: tuple[int, int] | None = None,
    ) -> bytes:
        normalized = self._normalize_path(storage_path)
        data = self.storage_objects.get(normalized) or self.storage_objects.get(storage_path)
        if data is None:
            raise ApiError(
                status_code=404,
                code="storage_object_not_found",
                message=f"File '{normalized}' was not found in Firebase Storage",
            )
        if byte_range is not None:
            start, end = byte_range
            return data[start : end + 1]
        return data

    async def create_ai_session(self, payload: dict[str, Any]) -> dict[str, Any]:
        session_id = str(uuid4())
        row = {"id": session_id, **payload}
        self.sessions[session_id] = row
        return dict(row)

    async def get_ai_session(self, session_id: str) -> dict[str, Any] | None:
        row = self.sessions.get(session_id)
        return dict(row) if row else None

    async def get_session_messages(
        self, session_id: str, *, limit: int = 12
    ) -> list[dict[str, Any]]:
        rows = [m for m in self.messages if m["session_id"] == session_id]
        return [dict(r) for r in rows[-limit:]]

    async def create_ai_message(self, payload: dict[str, Any]) -> dict[str, Any]:
        row = {"id": str(uuid4()), **payload}
        self.messages.append(row)
        return dict(row)

    async def create_notification(
        self, payload: dict[str, Any], *, send_fcm: bool = True
    ) -> dict[str, Any]:
        row = {"id": str(uuid4()), **payload}
        self.notifications.append(row)
        return dict(row)


class FakeAiGatewayService:
    """Deterministic mock AI Gateway returning scripted responses & valid 1536-dim vectors."""

    def __init__(self) -> None:
        self.queued_chat_outputs: list[str] = []
        self.chat_calls: list[dict[str, Any]] = []
        self.embedding_calls: list[list[str]] = []

    async def aclose(self) -> None:
        return None

    async def chat_complete(
        self,
        *,
        messages: list[dict[str, str]],
        model: str | None = None,
        temperature: float = 0.2,
        max_tokens: int = 2048,
        json_mode: bool = False,
    ) -> ChatCompletionResult:
        self.chat_calls.append(
            {
                "messages": messages,
                "model": model,
                "temperature": temperature,
                "max_tokens": max_tokens,
                "json_mode": json_mode,
            }
        )
        content = (
            self.queued_chat_outputs.pop(0)
            if self.queued_chat_outputs
            else "Grounded explanation citing [Page 1]."
        )
        resolved_model = model or "openai/gpt-4o-mini"
        prompt_tokens = 250
        completion_tokens = 120
        return ChatCompletionResult(
            content=content,
            model_used=resolved_model,
            prompt_tokens=prompt_tokens,
            completion_tokens=completion_tokens,
            total_tokens=prompt_tokens + completion_tokens,
            cost_usd=calculate_cost_usd(
                model=resolved_model,
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
            ),
        )

    async def create_embeddings(
        self,
        texts: list[str],
        *,
        model: str | None = None,
    ) -> EmbeddingResult:
        self.embedding_calls.append(list(texts))
        resolved_model = model or "openai/text-embedding-3-small"
        vectors = [[0.01 if idx == 0 else 0.0 for idx in range(1536)] for _ in texts]
        prompt_tokens = max(10, sum(len(t.split()) for t in texts))
        return EmbeddingResult(
            embeddings=vectors,
            model_used=resolved_model,
            prompt_tokens=prompt_tokens,
            cost_usd=calculate_cost_usd(model=resolved_model, prompt_tokens=prompt_tokens),
        )


@pytest.fixture
def test_settings() -> Settings:
    return Settings(
        app_env="test",
        firebase_project_id=TEST_PROJECT_ID,
        firebase_test_jwt_secret=TEST_JWT_SECRET,
        openrouter_api_key="test-openrouter-key",
        rate_limit_user_per_minute=100,
        rate_limit_ip_per_minute=200,
        daily_global_cost_cap_usd=25.0,
    )


@pytest.fixture
def fake_firebase() -> FakeFirebaseAdminClient:
    return FakeFirebaseAdminClient()


@pytest.fixture
def fake_ai_gateway() -> FakeAiGatewayService:
    return FakeAiGatewayService()


@pytest.fixture
def fake_job_enqueuer() -> FakeJobEnqueuer:
    return FakeJobEnqueuer()


@pytest.fixture
async def api_client(
    test_settings: Settings,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
    fake_job_enqueuer: FakeJobEnqueuer,
):
    app = create_app(test_settings)
    app.state.firebase = fake_firebase
    app.state.ai_gateway = fake_ai_gateway
    app.state.job_enqueuer = fake_job_enqueuer
    app.state.redis = FakeRedis()
    app.state.rate_limiter = RateLimiter(redis_client=None, settings=test_settings)

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        yield client
