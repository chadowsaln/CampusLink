"""Integration tests for all 9 FastAPI endpoints on the Firebase backend."""

from __future__ import annotations

import json
from uuid import uuid4

import httpx
import pytest
from httpx import AsyncClient

from app.modules.ai_gateway.service import AiGatewayService
from tests.conftest import (
    COURSE_ID,
    UNI_ID,
    USER_A_ID,
    USER_B_ID,
    FakeAiGatewayService,
    FakeFirebaseAdminClient,
    FakeJobEnqueuer,
    build_sample_pdf_bytes,
    make_firebase_jwt,
)


def _seed_ready_document(
    fake_firebase: FakeFirebaseAdminClient,
    *,
    owner_id: str = USER_A_ID,
) -> str:
    doc_id = str(uuid4())
    storage_path = f"ai-documents/{owner_id}/{doc_id}/os_notes.pdf"
    fake_firebase.documents[doc_id] = {
        "id": doc_id,
        "user_id": owner_id,
        "university_id": UNI_ID,
        "course_id": COURSE_ID,
        "title": "Operating Systems Ch 5 - CPU Scheduling.pdf",
        "storage_path": storage_path,
        "file_size_bytes": 4096,
        "page_count": 12,
        "status": "ready",
        "error_message": None,
        "visibility": "private",
        "is_deleted": False,
    }
    fake_firebase.chunks[doc_id] = [
        {
            "id": f"{doc_id}_0",
            "document_id": doc_id,
            "user_id": owner_id,
            "chunk_index": 0,
            "page_number": 3,
            "content": "Round Robin scheduling gives each process a fixed time quantum q.",
            "token_count": 18,
            "metadata": {"pages": [3]},
        },
        {
            "id": f"{doc_id}_1",
            "document_id": doc_id,
            "user_id": owner_id,
            "chunk_index": 1,
            "page_number": 7,
            "content": "Shortest Job First (SJF) minimizes average waiting time but risks starvation.",
            "token_count": 20,
            "metadata": {"pages": [7]},
        },
    ]
    return doc_id


@pytest.mark.asyncio
async def test_health_endpoint(api_client: AsyncClient) -> None:
    resp = await api_client.get("/api/v1/health")
    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "ok"
    assert body["backend"] == "firebase"
    assert body["redis"] == "ok"
    assert "x-request-id" in resp.headers


@pytest.mark.asyncio
async def test_document_ingest_and_status_lifecycle(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
    fake_job_enqueuer: FakeJobEnqueuer,
) -> None:
    doc_id = str(uuid4())
    storage_path = f"ai-documents/{USER_A_ID}/{doc_id}/lec1.pdf"
    pdf_bytes = build_sample_pdf_bytes(["CPU scheduling lecture"])

    fake_firebase.documents[doc_id] = {
        "id": doc_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Lecture 1.pdf",
        "storage_path": storage_path,
        "file_size_bytes": len(pdf_bytes),
        "page_count": None,
        "status": "pending",
        "error_message": None,
        "is_deleted": False,
    }
    fake_firebase.storage_objects[storage_path] = pdf_bytes

    # Non-owner User B cannot trigger ingestion -> 403
    token_b = make_firebase_jwt(USER_B_ID)
    resp_forbidden = await api_client.post(
        f"/api/v1/documents/{doc_id}/ingest",
        headers={"Authorization": f"Bearer {token_b}"},
    )
    assert resp_forbidden.status_code == 403

    # Owner User A triggers ingestion -> 202 Accepted
    token_a = make_firebase_jwt(USER_A_ID)
    idem_key = str(uuid4())
    resp = await api_client.post(
        f"/api/v1/documents/{doc_id}/ingest",
        headers={
            "Authorization": f"Bearer {token_a}",
            "X-Idempotency-Key": idem_key,
        },
    )
    assert resp.status_code == 202
    body = resp.json()
    assert body["document_id"] == doc_id
    assert body["status"] == "processing"
    assert idem_key in body["job_id"]
    assert len(fake_job_enqueuer.enqueued) == 1

    # Status endpoint reports processing state & chunks_count
    status_resp = await api_client.get(
        f"/api/v1/documents/{doc_id}/status",
        headers={"Authorization": f"Bearer {token_a}"},
    )
    assert status_resp.status_code == 200
    assert status_resp.json()["status"] == "processing"
    assert status_resp.json()["chunks_count"] == 0

    # Non-PDF magic bytes rejected with 415
    fake_doc_id = str(uuid4())
    fake_path = f"ai-documents/{USER_A_ID}/{fake_doc_id}/malware.pdf"
    fake_firebase.documents[fake_doc_id] = {
        "id": fake_doc_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Fake.pdf",
        "storage_path": fake_path,
        "file_size_bytes": 512,
        "status": "pending",
        "is_deleted": False,
    }
    fake_firebase.storage_objects[fake_path] = b"#!/bin/sh\nrm -rf /"
    resp_invalid = await api_client.post(
        f"/api/v1/documents/{fake_doc_id}/ingest",
        headers={"Authorization": f"Bearer {token_a}"},
    )
    assert resp_invalid.status_code == 415
    assert resp_invalid.json()["error"]["code"] == "invalid_file_type"


@pytest.mark.asyncio
async def test_summarize_document_and_explain_endpoints(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
) -> None:
    doc_id = _seed_ready_document(fake_firebase, owner_id=USER_A_ID)
    token_a = make_firebase_jwt(USER_A_ID)

    fake_ai_gateway.queued_chat_outputs.append(
        json.dumps(
            {
                "summary": "## جدولة المعالج\n- خوارزمية Round Robin تعتمد على شريحة زمنية [Page 3].",
                "key_terms": ["Round Robin", "Time Quantum", "SJF", "Starvation"],
            }
        )
    )

    resp = await api_client.post(
        "/api/v1/ai/summarize",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "document_id": doc_id,
            "language": "ar",
            "detail_level": "standard",
        },
    )
    assert resp.status_code == 200
    body = resp.json()
    assert "Round Robin" in body["summary"]
    assert "SJF" in body["key_terms"]
    assert len(body["citations"]) == 2
    assert body["citations"][0]["page_number"] == 3
    assert body["usage"]["total_tokens"] == 370

    fake_ai_gateway.queued_chat_outputs.append(
        "Shortest Job First minimizes average waiting time [Page 7]."
    )
    explain_resp = await api_client.post(
        "/api/v1/ai/explain",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "topic": "Explain Shortest Job First starvation",
            "document_ids": [doc_id],
            "language": "en",
            "level": "university",
        },
    )
    assert explain_resp.status_code == 200
    explain_body = explain_resp.json()
    assert "Shortest Job First" in explain_body["explanation"]
    assert len(explain_body["citations"]) == 2


@pytest.mark.asyncio
async def test_generate_quiz_with_json_repair_retry_and_quota_tracking(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
) -> None:
    doc_id = _seed_ready_document(fake_firebase, owner_id=USER_A_ID)
    token_a = make_firebase_jwt(USER_A_ID)

    fake_ai_gateway.queued_chat_outputs.append("NOT VALID JSON {")
    fake_ai_gateway.queued_chat_outputs.append(
        json.dumps(
            {
                "quiz_title": "CPU Scheduling Practice Quiz",
                "questions": [
                    {
                        "id": "q1",
                        "type": "mcq",
                        "question": "Which algorithm gives every process a fixed time quantum?",
                        "options": ["FCFS", "Round Robin", "SJF", "Priority"],
                        "correct_index": 1,
                        "explanation": "Round Robin assigns a fixed time quantum q.",
                        "source_page": 3,
                    },
                    {
                        "id": "q2",
                        "type": "true_false",
                        "question": "SJF can cause starvation for long processes.",
                        "options": ["True", "False"],
                        "correct_index": 0,
                        "explanation": "Continuous short jobs can starve longer jobs.",
                        "source_page": 7,
                    },
                ],
            }
        )
    )

    resp = await api_client.post(
        "/api/v1/ai/quizzes/generate",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "document_id": doc_id,
            "question_count": 2,
            "difficulty": "medium",
            "question_types": ["mcq", "true_false"],
            "language": "en",
        },
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["quiz_title"] == "CPU Scheduling Practice Quiz"
    assert len(body["questions"]) == 2
    assert body["questions"][0]["correct_index"] == 1
    assert body["questions"][1]["type"] == "true_false"
    assert len(fake_ai_gateway.chat_calls) == 2

    quota_resp = await api_client.get(
        "/api/v1/quotas/me", headers={"Authorization": f"Bearer {token_a}"}
    )
    assert quota_resp.json()["used"]["ai_requests_count"] == 1
    assert quota_resp.json()["used"]["quizzes_generated"] == 1


@pytest.mark.asyncio
async def test_generate_flashcards_and_rag_chat_access_isolation(
    api_client: AsyncClient,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
) -> None:
    doc_id = _seed_ready_document(fake_firebase, owner_id=USER_A_ID)
    token_a = make_firebase_jwt(USER_A_ID)
    token_b = make_firebase_jwt(USER_B_ID)

    fake_ai_gateway.queued_chat_outputs.append(
        json.dumps(
            {
                "deck_title": "CPU Scheduling Deck",
                "cards": [
                    {
                        "id": "fc1",
                        "front": "What is a time quantum in Round Robin?",
                        "back": "The fixed CPU time slice allotted to each ready process.",
                        "hint": "Symbol q",
                        "source_page": 3,
                    }
                ],
            }
        )
    )
    fc_resp = await api_client.post(
        "/api/v1/ai/flashcards/generate",
        headers={"Authorization": f"Bearer {token_a}"},
        json={"document_id": doc_id, "card_count": 1, "language": "en"},
    )
    assert fc_resp.status_code == 200
    assert fc_resp.json()["cards"][0]["source_page"] == 3

    fake_ai_gateway.queued_chat_outputs.append("Round Robin uses a fixed time quantum [Page 3].")
    chat_resp_1 = await api_client.post(
        "/api/v1/ai/chat",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "message": "How does Round Robin work?",
            "document_ids": [doc_id],
            "language": "en",
        },
    )
    assert chat_resp_1.status_code == 200
    session_id = chat_resp_1.json()["session_id"]
    assert len(chat_resp_1.json()["citations"]) == 2

    fake_ai_gateway.queued_chat_outputs.append("SJF risks starvation of long jobs [Page 7].")
    chat_resp_2 = await api_client.post(
        "/api/v1/ai/chat",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "session_id": session_id,
            "message": "And what is the downside of SJF?",
            "language": "en",
        },
    )
    assert chat_resp_2.status_code == 200
    assert chat_resp_2.json()["session_id"] == session_id

    hijack_session = await api_client.post(
        "/api/v1/ai/chat",
        headers={"Authorization": f"Bearer {token_b}"},
        json={"session_id": session_id, "message": "Read their history"},
    )
    assert hijack_session.status_code == 403

    hijack_doc = await api_client.post(
        "/api/v1/ai/chat",
        headers={"Authorization": f"Bearer {token_b}"},
        json={"document_ids": [doc_id], "message": "Leak private notes"},
    )
    assert hijack_doc.status_code == 403


@pytest.mark.asyncio
async def test_summarize_raw_text_and_gateway_fallback(
    api_client: AsyncClient,
    fake_ai_gateway: FakeAiGatewayService,
    test_settings,
) -> None:
    token_a = make_firebase_jwt(USER_A_ID)
    fake_ai_gateway.queued_chat_outputs.append(
        json.dumps({"summary": "## Summary\n- Key concept.", "key_terms": ["Key concept"]})
    )
    resp = await api_client.post(
        "/api/v1/ai/summarize",
        headers={"Authorization": f"Bearer {token_a}"},
        json={
            "text": "Distributed consensus ensures all non-faulty replicas agree on a value.",
            "language": "en",
            "detail_level": "brief",
        },
    )
    assert resp.status_code == 200
    assert resp.json()["document_id"] is None
    assert "Key concept" in resp.json()["key_terms"]

    attempted_models: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content.decode())
        attempted_models.append(body["model"])
        if len(attempted_models) == 1:
            return httpx.Response(503, json={"error": "primary overloaded"})
        return httpx.Response(
            200,
            json={
                "model": body["model"],
                "choices": [{"message": {"content": "Fallback succeeded"}}],
                "usage": {"prompt_tokens": 1000, "completion_tokens": 500, "total_tokens": 1500},
            },
        )

    transport = httpx.MockTransport(handler)
    async with httpx.AsyncClient(transport=transport) as http_client:
        gateway = AiGatewayService(test_settings, http_client=http_client)
        res = await gateway.chat_complete(messages=[{"role": "user", "content": "hi"}])

    assert attempted_models == [test_settings.ai_chat_model, test_settings.ai_fallback_chat_model]
    assert res.content == "Fallback succeeded"
    assert res.total_tokens == 1500
    assert res.cost_usd > 0
