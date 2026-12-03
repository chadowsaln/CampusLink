"""Unit tests for PDF magic bytes, bilingual Arabic/English extraction, chunking, and ARQ worker."""

from __future__ import annotations

from uuid import uuid4

import pytest

from app.core.config import Settings
from app.core.errors import InvalidFileTypeError
from app.modules.rag.chunker import chunk_pages, estimate_token_count
from app.modules.rag.pdf_extractor import (
    ExtractedPage,
    extract_pdf_pages,
    is_valid_pdf_bytes,
    normalize_extracted_text,
)
from app.workers.pdf_worker import process_pdf_document
from tests.conftest import (
    UNI_ID,
    USER_A_ID,
    FakeAiGatewayService,
    FakeFirebaseAdminClient,
    build_sample_pdf_bytes,
)


def test_pdf_magic_bytes_validation() -> None:
    valid_pdf = build_sample_pdf_bytes(["Hello CampusLink"])
    assert is_valid_pdf_bytes(valid_pdf) is True
    assert is_valid_pdf_bytes(b"Not a PDF at all") is False
    assert is_valid_pdf_bytes(b"\x89PNG\r\n\x1a\nfake-image") is False
    assert is_valid_pdf_bytes(b"") is False

    with pytest.raises(InvalidFileTypeError):
        extract_pdf_pages(b"<html>fake pdf</html>")


def test_extract_multipage_pdf_preserves_page_numbers() -> None:
    pdf_bytes = build_sample_pdf_bytes(
        [
            "Chapter 1: Relational Algebra.\n\nSelection and projection filter tuples.",
            "Chapter 2: B+ Trees.\n\nBalanced search trees keep disk I/O logarithmic.",
            "Chapter 3: Transactions.\n\nACID guarantees atomicity and isolation.",
        ]
    )
    pages, total_pages = extract_pdf_pages(pdf_bytes)
    assert total_pages == 3
    assert len(pages) == 3
    assert [p.page_number for p in pages] == [1, 2, 3]
    assert "Relational Algebra" in pages[0].text
    assert "B+ Trees" in pages[1].text
    assert "ACID" in pages[2].text


def test_normalize_and_chunk_bilingual_arabic_and_english_with_overlap() -> None:
    raw_ar = "مقدمة\u200f   في   هياكل   البيانات\x00\n\n\n\nالمصفوفات والقوائم المتصلة."
    cleaned = normalize_extracted_text(raw_ar)
    assert "\x00" not in cleaned
    assert "\u200f" not in cleaned
    assert "مقدمة في هياكل البيانات" in cleaned

    p1_para = (
        "في علم الحاسوب تعتبر الأشجار المتوازنة مثل شجرة AVL وشجرة الأحمر والأسود "
        "من أهم هياكل البيانات للبحث السريع بوقت لوغاريتمي. "
    ) * 12
    p2_para = (
        "Dynamic programming solves optimization problems by combining solutions "
        "to overlapping subproblems using memoization or tabulation. "
    ) * 12

    pages = [
        ExtractedPage(page_number=1, text=f"{p1_para}\n\n{p1_para}"),
        ExtractedPage(page_number=2, text=f"{p2_para}\n\n{p2_para}"),
    ]

    chunks = chunk_pages(pages, target_tokens=180, overlap_tokens=40)
    assert len(chunks) >= 3
    assert [c.chunk_index for c in chunks] == list(range(len(chunks)))
    assert chunks[0].page_number == 1
    assert any(c.page_number == 2 for c in chunks)
    for chunk in chunks:
        assert chunk.token_count > 0
        assert estimate_token_count(chunk.content) == chunk.token_count
        assert "pages" in chunk.metadata


@pytest.mark.asyncio
async def test_arq_pdf_worker_end_to_end_ready_and_notification(
    test_settings: Settings,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
) -> None:
    doc_id = str(uuid4())
    storage_path = f"ai-documents/{USER_A_ID}/{doc_id}/algorithms.pdf"
    pdf_bytes = build_sample_pdf_bytes(
        [
            "Lecture 1: Merge Sort divides the array into halves and merges sorted subarrays.",
            "Lecture 2: Quick Sort partitions around a pivot with average O(n log n) time.",
        ]
    )

    fake_firebase.documents[doc_id] = {
        "id": doc_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Algorithms Week 1.pdf",
        "storage_path": storage_path,
        "file_size_bytes": len(pdf_bytes),
        "status": "processing",
        "is_deleted": False,
    }
    fake_firebase.storage_objects[storage_path] = pdf_bytes

    ctx = {
        "settings": test_settings,
        "firebase": fake_firebase,
        "ai_gateway": fake_ai_gateway,
    }
    result = await process_pdf_document(ctx, doc_id, USER_A_ID)

    assert result["status"] == "ready"
    assert result["page_count"] == 2
    assert result["chunks_count"] >= 1

    updated_doc = fake_firebase.documents[doc_id]
    assert updated_doc["status"] == "ready"
    assert updated_doc["page_count"] == 2
    assert updated_doc["error_message"] is None

    stored_chunks = fake_firebase.chunks[doc_id]
    assert len(stored_chunks) == result["chunks_count"]
    assert stored_chunks[0]["page_number"] == 1
    assert len(stored_chunks[0]["embedding"]) == 1536

    assert len(fake_firebase.notifications) == 1
    assert fake_firebase.notifications[0]["type"] == "ai_document_ready"


@pytest.mark.asyncio
async def test_arq_pdf_worker_marks_failed_on_corrupt_file(
    test_settings: Settings,
    fake_firebase: FakeFirebaseAdminClient,
    fake_ai_gateway: FakeAiGatewayService,
) -> None:
    doc_id = str(uuid4())
    storage_path = f"ai-documents/{USER_A_ID}/{doc_id}/corrupt.pdf"
    fake_firebase.documents[doc_id] = {
        "id": doc_id,
        "user_id": USER_A_ID,
        "university_id": UNI_ID,
        "title": "Corrupt.pdf",
        "storage_path": storage_path,
        "file_size_bytes": 128,
        "status": "processing",
        "is_deleted": False,
    }
    fake_firebase.storage_objects[storage_path] = b"plain text pretending to be pdf"

    ctx = {
        "settings": test_settings,
        "firebase": fake_firebase,
        "ai_gateway": fake_ai_gateway,
    }
    result = await process_pdf_document(ctx, doc_id, USER_A_ID)

    assert result["status"] == "failed"
    assert fake_firebase.documents[doc_id]["status"] == "failed"
    assert fake_firebase.documents[doc_id]["error_message"]
    assert fake_firebase.notifications[0]["type"] == "ai_document_failed"
