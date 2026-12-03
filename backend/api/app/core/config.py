"""Application configuration powered by Pydantic Settings (Firebase Edition)."""

from functools import lru_cache
from typing import Literal

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    # Application
    app_env: Literal["development", "staging", "production", "test"] = "development"
    app_debug: bool = False
    app_host: str = "0.0.0.0"
    app_port: int = 8000
    app_version: str = "2.0.0"
    cors_origins: list[str] = Field(
        default_factory=lambda: ["http://localhost:3000", "http://localhost:8080"]
    )

    # Firebase (Auth + Cloud Firestore + Cloud Storage + FCM)
    firebase_project_id: str = "campuslink-dev"
    firebase_storage_bucket: str = ""
    firebase_credentials_path: str = ""
    firebase_credentials_json: str = ""
    firebase_ai_documents_prefix: str = "ai-documents"
    firebase_jwt_jwks_url: str = (
        "https://www.googleapis.com/service_accounts/v1/jwk/"
        "securetoken@system.gserviceaccount.com"
    )
    firebase_auth_emulator_host: str = ""
    firestore_emulator_host: str = ""
    firebase_storage_emulator_host: str = ""
    # Strictly test-only HS256 secret (ignored outside app_env == "test")
    firebase_test_jwt_secret: str = ""

    # Redis & ARQ
    redis_url: str = "redis://localhost:6379/0"
    arq_queue_name: str = "campuslink:pdf_ingest"

    # Rate Limiting
    rate_limit_user_per_minute: int = 30
    rate_limit_ip_per_minute: int = 60

    # AI Gateway
    ai_provider: Literal["openrouter", "openai"] = "openrouter"
    openrouter_api_key: str = ""
    openrouter_base_url: str = "https://openrouter.ai/api/v1"
    openrouter_site_url: str = "https://campuslink.app"
    openrouter_app_name: str = "CampusLink"
    openai_api_key: str = ""
    openai_base_url: str = "https://api.openai.com/v1"
    ai_timeout_seconds: float = 60.0

    ai_chat_model: str = "openai/gpt-4o-mini"
    ai_fallback_chat_model: str = "google/gemini-2.0-flash-001"
    ai_embedding_model: str = "openai/text-embedding-3-small"
    ai_embedding_dimensions: int = 1536

    # FinOps Safety Circuit Breaker
    daily_global_cost_cap_usd: float = 25.0

    # RAG & Chunking
    rag_chunk_target_tokens: int = 650
    rag_chunk_overlap_tokens: int = 90
    rag_embedding_batch_size: int = 32
    rag_default_match_threshold: float = 0.30
    rag_default_match_count: int = 8

    @field_validator("ai_embedding_dimensions")
    @classmethod
    def validate_embedding_dimensions(cls, value: int) -> int:
        if value != 1536:
            raise ValueError(
                "ai_embedding_dimensions must be 1536 to match Firestore Vector Search index"
            )
        return value

    @property
    def effective_storage_bucket(self) -> str:
        if self.firebase_storage_bucket:
            return self.firebase_storage_bucket
        return f"{self.firebase_project_id}.firebasestorage.app"

    @property
    def firebase_jwt_issuer(self) -> str:
        return f"https://securetoken.google.com/{self.firebase_project_id}"


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    return Settings()
