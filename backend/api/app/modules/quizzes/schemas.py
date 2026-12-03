"""Strict Pydantic schemas for generated quizzes and flashcard decks."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, model_validator

from app.modules.tutor.schemas import UsageMetrics

QuestionType = Literal["mcq", "true_false"]


# ----------------------------------------------------------------------------
# POST /api/v1/ai/quizzes/generate
# ----------------------------------------------------------------------------


class QuizGenerateRequest(BaseModel):
    document_id: str
    course_id: str | None = None
    question_count: int = Field(default=10, ge=1, le=30)
    difficulty: Literal["easy", "medium", "hard"] = "medium"
    question_types: list[QuestionType] = Field(
        default_factory=lambda: ["mcq", "true_false"],
        min_length=1,
    )
    language: Literal["ar", "en"] = "ar"


class QuizQuestion(BaseModel):
    id: str = Field(..., min_length=1)
    type: QuestionType
    question: str = Field(..., min_length=3)
    options: list[str] = Field(..., min_length=2, max_length=6)
    correct_index: int = Field(..., ge=0)
    explanation: str = Field(..., min_length=1)
    source_page: int | None = Field(default=None, ge=1)

    @model_validator(mode="after")
    def validate_options_and_index(self) -> QuizQuestion:
        if self.type == "true_false" and len(self.options) != 2:
            raise ValueError("true_false questions must have exactly 2 options")
        if self.type == "mcq" and len(self.options) < 3:
            raise ValueError("mcq questions must have at least 3 options")
        if self.correct_index >= len(self.options):
            raise ValueError(
                f"correct_index ({self.correct_index}) out of bounds for {len(self.options)} options"
            )
        return self


class QuizModelOutput(BaseModel):
    quiz_title: str = Field(..., min_length=1)
    questions: list[QuizQuestion] = Field(..., min_length=1)


class QuizGenerateResponse(BaseModel):
    session_id: str
    quiz_title: str
    difficulty: Literal["easy", "medium", "hard"]
    language: Literal["ar", "en"]
    questions: list[QuizQuestion]
    usage: UsageMetrics


# ----------------------------------------------------------------------------
# POST /api/v1/ai/flashcards/generate
# ----------------------------------------------------------------------------


class FlashcardsGenerateRequest(BaseModel):
    document_id: str
    course_id: str | None = None
    card_count: int = Field(default=12, ge=1, le=50)
    language: Literal["ar", "en"] = "ar"


class FlashcardItem(BaseModel):
    id: str = Field(..., min_length=1)
    front: str = Field(..., min_length=1)
    back: str = Field(..., min_length=1)
    hint: str | None = None
    source_page: int | None = Field(default=None, ge=1)


class FlashcardsModelOutput(BaseModel):
    deck_title: str = Field(..., min_length=1)
    cards: list[FlashcardItem] = Field(..., min_length=1)


class FlashcardsGenerateResponse(BaseModel):
    session_id: str
    deck_title: str
    language: Literal["ar", "en"]
    cards: list[FlashcardItem]
    usage: UsageMetrics
