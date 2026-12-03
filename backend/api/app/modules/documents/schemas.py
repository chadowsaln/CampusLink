"""Pydantic schemas for document ingestion and status endpoints."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field


class DocumentIngestResponse(BaseModel):
    document_id: str
    status: Literal["processing"] = "processing"
    job_id: str = Field(..., description="ARQ background job identifier")


class DocumentStatusResponse(BaseModel):
    document_id: str
    status: Literal["pending", "processing", "ready", "failed"]
    page_count: int | None = None
    chunks_count: int = 0
    error_message: str | None = None
