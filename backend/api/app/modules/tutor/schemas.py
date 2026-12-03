"""Pydantic schemas for AI Tutor (summarize, explain, chat) and daily quota reporting."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, model_validator


class CitationItem(BaseModel):
    chunk_id: str
    document_id: str
    page_number: int | None = None
    excerpt: str


class UsageMetrics(BaseModel):
    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0
    cost_usd: float = 0.0
    model_used: str


# ----------------------------------------------------------------------------
# POST /api/v1/ai/summarize
# ----------------------------------------------------------------------------


class SummarizeRequest(BaseModel):
    document_id: str | None = None
    text: str | None = Field(default=None, min_length=20, max_length=40000)
    course_id: str | None = None
    language: Literal["ar", "en"] = "ar"
    detail_level: Literal["brief", "standard", "deep"] = "standard"

    @model_validator(mode="after")
    def require_document_or_text(self) -> SummarizeRequest:
        if not self.document_id and not (self.text and self.text.strip()):
            raise ValueError("Either 'document_id' or 'text' must be provided")
        return self


class SummarizeResponse(BaseModel):
    session_id: str
    document_id: str | None = None
    language: Literal["ar", "en"]
    detail_level: Literal["brief", "standard", "deep"]
    summary: str
    key_terms: list[str] = Field(default_factory=list)
    citations: list[CitationItem] = Field(default_factory=list)
    usage: UsageMetrics


# ----------------------------------------------------------------------------
# POST /api/v1/ai/explain
# ----------------------------------------------------------------------------


class ExplainRequest(BaseModel):
    topic: str = Field(..., min_length=2, max_length=1000)
    document_ids: list[str] = Field(default_factory=list, max_length=10)
    course_id: str | None = None
    language: Literal["ar", "en"] = "ar"
    level: Literal["beginner", "university", "advanced"] = "university"


class ExplainResponse(BaseModel):
    session_id: str
    topic: str
    language: Literal["ar", "en"]
    level: Literal["beginner", "university", "advanced"]
    explanation: str
    citations: list[CitationItem] = Field(default_factory=list)
    usage: UsageMetrics


# ----------------------------------------------------------------------------
# POST /api/v1/ai/chat
# ----------------------------------------------------------------------------


class ChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=4000)
    session_id: str | None = None
    document_ids: list[str] = Field(default_factory=list, max_length=10)
    course_id: str | None = None
    language: Literal["ar", "en"] = "ar"


class ChatResponse(BaseModel):
    session_id: str
    message_id: str
    answer: str
    citations: list[CitationItem] = Field(default_factory=list)
    usage: UsageMetrics


# ----------------------------------------------------------------------------
# GET /api/v1/quotas/me
# ----------------------------------------------------------------------------


class QuotaLimitsSchema(BaseModel):
    ai_requests_daily: int
    pdf_uploads_daily: int
    max_file_size_bytes: int
    quizzes_daily: int


class QuotaUsedSchema(BaseModel):
    ai_requests_count: int
    ai_tokens_used: int
    pdf_uploads_count: int
    quizzes_generated: int
    estimated_cost_usd: float


class QuotaRemainingSchema(BaseModel):
    ai_requests: int
    pdf_uploads: int
    quizzes: int


class QuotaMeResponse(BaseModel):
    user_id: str
    plan_tier: Literal["free", "student_plus", "university_enterprise"]
    quota_date: str
    resets_at: str
    limits: QuotaLimitsSchema
    used: QuotaUsedSchema
    remaining: QuotaRemainingSchema
