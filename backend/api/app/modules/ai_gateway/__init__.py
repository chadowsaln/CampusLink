"""AI Gateway abstraction layer (OpenRouter / OpenAI) with cost accounting."""

from app.modules.ai_gateway.models import ChatCompletionResult, EmbeddingResult, calculate_cost_usd
from app.modules.ai_gateway.service import AiGatewayService

__all__ = [
    "AiGatewayService",
    "ChatCompletionResult",
    "EmbeddingResult",
    "calculate_cost_usd",
]
