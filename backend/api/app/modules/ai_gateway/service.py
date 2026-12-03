"""Unified async AI Gateway supporting OpenRouter and direct OpenAI with fallback."""

from __future__ import annotations

import logging
from typing import Any

import httpx

from app.core.config import Settings
from app.core.errors import UpstreamAiError
from app.modules.ai_gateway.models import (
    ChatCompletionResult,
    EmbeddingResult,
    calculate_cost_usd,
)

logger = logging.getLogger(__name__)


class AiGatewayService:
    """Routes chat completions and 1536-dim embeddings with fallback & USD cost tracking."""

    def __init__(self, settings: Settings, http_client: httpx.AsyncClient | None = None) -> None:
        self._settings = settings
        self._owns_client = http_client is None
        self._client = http_client or httpx.AsyncClient(
            timeout=httpx.Timeout(settings.ai_timeout_seconds),
        )

    async def aclose(self) -> None:
        if self._owns_client:
            await self._client.aclose()

    def _endpoint_and_headers(self, *, provider: str | None = None) -> tuple[str, dict[str, str]]:
        selected = provider or self._settings.ai_provider
        if selected == "openrouter":
            if not self._settings.openrouter_api_key:
                if self._settings.openai_api_key:
                    return self._endpoint_and_headers(provider="openai")
                raise UpstreamAiError("OPENROUTER_API_KEY is not configured")
            return (
                self._settings.openrouter_base_url.rstrip("/"),
                {
                    "Authorization": f"Bearer {self._settings.openrouter_api_key}",
                    "HTTP-Referer": self._settings.openrouter_site_url,
                    "X-Title": self._settings.openrouter_app_name,
                    "Content-Type": "application/json",
                },
            )

        if not self._settings.openai_api_key:
            raise UpstreamAiError("OPENAI_API_KEY is not configured")
        return (
            self._settings.openai_base_url.rstrip("/"),
            {
                "Authorization": f"Bearer {self._settings.openai_api_key}",
                "Content-Type": "application/json",
            },
        )

    def _normalize_model_for_provider(self, model: str, provider: str) -> str:
        if provider == "openai" and model.startswith("openai/"):
            return model.split("/", 1)[1]
        return model

    async def chat_complete(
        self,
        *,
        messages: list[dict[str, str]],
        model: str | None = None,
        temperature: float = 0.2,
        max_tokens: int = 2048,
        json_mode: bool = False,
    ) -> ChatCompletionResult:
        primary_model = model or self._settings.ai_chat_model
        candidate_models = [primary_model]
        if (
            self._settings.ai_fallback_chat_model
            and self._settings.ai_fallback_chat_model != primary_model
        ):
            candidate_models.append(self._settings.ai_fallback_chat_model)

        last_error: Exception | None = None
        for idx, candidate in enumerate(candidate_models):
            try:
                return await self._call_chat_completion(
                    messages=messages,
                    model=candidate,
                    temperature=temperature,
                    max_tokens=max_tokens,
                    json_mode=json_mode,
                )
            except UpstreamAiError as exc:
                last_error = exc
                if idx + 1 < len(candidate_models):
                    logger.warning(
                        "Primary model '%s' failed (%s); falling back to '%s'",
                        candidate,
                        exc.message,
                        candidate_models[idx + 1],
                    )
                    continue
                raise

        raise last_error or UpstreamAiError("All AI models failed")

    async def _call_chat_completion(
        self,
        *,
        messages: list[dict[str, str]],
        model: str,
        temperature: float,
        max_tokens: int,
        json_mode: bool,
    ) -> ChatCompletionResult:
        provider = self._settings.ai_provider
        if provider == "openrouter" and not self._settings.openrouter_api_key:
            provider = "openai"
        base_url, headers = self._endpoint_and_headers(provider=provider)
        resolved_model = self._normalize_model_for_provider(model, provider)

        payload: dict[str, Any] = {
            "model": resolved_model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_tokens,
        }
        if json_mode:
            payload["response_format"] = {"type": "json_object"}

        try:
            response = await self._client.post(
                f"{base_url}/chat/completions",
                headers=headers,
                json=payload,
            )
        except httpx.HTTPError as exc:
            raise UpstreamAiError(f"AI provider network error: {exc}") from exc

        if not response.is_success:
            raise UpstreamAiError(
                f"AI provider returned HTTP {response.status_code}: {response.text[:300]}"
            )

        body = response.json()
        choices = body.get("choices") or []
        if not choices:
            raise UpstreamAiError("AI provider returned an empty choices list")

        content = str((choices[0].get("message") or {}).get("content") or "").strip()
        usage = body.get("usage") or {}
        prompt_tokens = int(usage.get("prompt_tokens") or 0)
        completion_tokens = int(usage.get("completion_tokens") or 0)
        total_tokens = int(usage.get("total_tokens") or (prompt_tokens + completion_tokens))
        model_used = str(body.get("model") or resolved_model)

        # Prefer provider-reported cost when available (OpenRouter), else compute deterministically
        provider_cost = usage.get("cost")
        if isinstance(provider_cost, (int, float)) and provider_cost >= 0:
            cost_usd = round(float(provider_cost), 6)
        else:
            cost_usd = calculate_cost_usd(
                model=model_used,
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
            )

        return ChatCompletionResult(
            content=content,
            model_used=model_used,
            prompt_tokens=prompt_tokens,
            completion_tokens=completion_tokens,
            total_tokens=total_tokens,
            cost_usd=cost_usd,
        )

    async def create_embeddings(
        self,
        texts: list[str],
        *,
        model: str | None = None,
    ) -> EmbeddingResult:
        if not texts:
            return EmbeddingResult(
                embeddings=[],
                model_used=model or self._settings.ai_embedding_model,
                prompt_tokens=0,
                cost_usd=0.0,
            )

        provider = self._settings.ai_provider
        if provider == "openrouter" and not self._settings.openrouter_api_key:
            provider = "openai"
        base_url, headers = self._endpoint_and_headers(provider=provider)
        resolved_model = self._normalize_model_for_provider(
            model or self._settings.ai_embedding_model, provider
        )

        payload: dict[str, Any] = {
            "model": resolved_model,
            "input": texts,
            "dimensions": self._settings.ai_embedding_dimensions,
        }

        try:
            response = await self._client.post(
                f"{base_url}/embeddings",
                headers=headers,
                json=payload,
            )
        except httpx.HTTPError as exc:
            raise UpstreamAiError(f"Embedding provider network error: {exc}") from exc

        if not response.is_success:
            raise UpstreamAiError(
                f"Embedding provider returned HTTP {response.status_code}: {response.text[:300]}"
            )

        body = response.json()
        data = sorted(body.get("data") or [], key=lambda item: int(item.get("index", 0)))
        if len(data) != len(texts):
            raise UpstreamAiError(
                f"Expected {len(texts)} embeddings from provider, got {len(data)}"
            )

        embeddings: list[list[float]] = []
        for item in data:
            vec = [float(x) for x in item.get("embedding", [])]
            if len(vec) != self._settings.ai_embedding_dimensions:
                raise UpstreamAiError(
                    f"Invalid embedding dimension {len(vec)}; expected "
                    f"{self._settings.ai_embedding_dimensions}"
                )
            embeddings.append(vec)

        usage = body.get("usage") or {}
        prompt_tokens = int(usage.get("prompt_tokens") or usage.get("total_tokens") or 0)
        model_used = str(body.get("model") or resolved_model)
        cost_usd = calculate_cost_usd(model=model_used, prompt_tokens=prompt_tokens)

        return EmbeddingResult(
            embeddings=embeddings,
            model_used=model_used,
            prompt_tokens=prompt_tokens,
            cost_usd=cost_usd,
        )
