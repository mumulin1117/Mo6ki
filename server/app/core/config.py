from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_prefix="MOKI_",
        extra="ignore",
    )

    app_name: str = "MoKi API"
    app_version: str = "0.1.0"
    api_v1_prefix: str = "/api/v1"
    database_url: str = "postgresql+asyncpg://localhost:5432/moki_dev"
    redis_url: str = "redis://127.0.0.1:6379/1"
    email_code_ttl_seconds: int = 600
    email_code_retry_after_seconds: int = 60
    email_universal_code: str | None = None
    avatar_max_bytes: int = 5 * 1024 * 1024
    oss_endpoint: str = "https://oss-us-west-1.aliyuncs.com"
    oss_bucket_name: str = "mhldappleres"
    oss_access_key_id: str | None = None
    oss_access_key_secret: str | None = None
    oss_avatar_prefix: str = "avatars"
    oss_public_base_url: str | None = None
    gift_asset_base_url: str | None = None
    apple_client_id: str | None = None
    apple_team_id: str | None = None
    apple_key_id: str | None = None
    apple_private_key: str | None = None
    apple_token_encryption_key: str | None = None
    moderation_admin_api_key: str | None = None


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
