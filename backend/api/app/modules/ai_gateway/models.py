"""Typed responses and exact USD pricing table for AI Gateway."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class ModelPricing:
    """USD price per 1,000,000 tokens."""

    input_per_million: float
    output_per_million: float


# Reference pricing table (USD / 1M tokens) — updated for OpenRouter & direct OpenAI
MODEL_PRICING_TABLE: dict[str, ModelPricing] = {
    "openai/gpt-4o-mini": ModelPricing(input_per_million=0.15, output_per_million=0.60),
    "gpt-4o-mini": ModelPricing(input_per_million=0.15, output_per_million=0.60),
    "openai/gpt-4o": ModelPricing(input_per_million=2.50, output_per_million=10.00),
    "gpt-4o": ModelPricing(input_per_million=2.50, output_per_million=10.00),
    "google/gemini-2.0-flash-001": ModelPricing(input_per_million=0.10, output_per_million=0.40),
    "anthropic/claude-3.5-haiku": ModelPricing(input_per_million=0.80, output_per_million=4.00),
    "openai/text-embedding-3-small": ModelPricing(input_per_million=0.02, output_per_million=0.0),
    "text-embedding-3-small": ModelPricing(input_per_million=0.02, output_per_million=0.0),
}

DEFAULT_PRICING = ModelPricing(input_per_million=0.50, output_per_million=1.50)


def calculate_cost_usd(
    *,
    model: str,
    prompt_tokens: int,
    completion_tokens: int = 0,
) -> float:
    pricing = MODEL_PRICING_TABLE.get(model, DEFAULT_PRICING)
    cost = (
        (max(0, prompt_tokens) * pricing.input_per_million)
        + (max(0, completion_tokens) * pricing.output_per_million)
    ) / 1_000_000.0
    return round(cost, 6)


@dataclass(frozen=True, slots=True)
class ChatCompletionResult:
    content: str
    model_used: str
    prompt_tokens: int
    completion_tokens: int
    total_tokens: int
    cost_usd: float


@dataclass(frozen=True, slots=True)
class EmbeddingResult:
    embeddings: list[list[float]]
    model_used: str
    prompt_tokens: int
    cost_usd: float
