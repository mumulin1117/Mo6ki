from datetime import UTC, datetime
from functools import lru_cache
import re

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_prefix="MOKI_",
        extra="ignore",
    )

    app_name: str = "Mivya API"
    app_version: str = "0.1.0"
    api_v1_prefix: str = "/api/v1"
    database_url: str = "postgresql+asyncpg://localhost:5432/moki_dev"
    rtc_stun_url: str = ""
    rtc_turn_url: str = ""
    rtc_turn_secret: SecretStr = SecretStr("")
    redis_url: str = "redis://127.0.0.1:6379/1"
    email_code_ttl_seconds: int = 600
    email_code_retry_after_seconds: int = 60
    app_review_email: str = ""
    app_review_business_id: int = 0
    app_review_code: SecretStr = SecretStr("")
    app_review_send_email: bool = False
    app_review_registration_emails: str = ""
    app_review_registration_until: datetime | None = None
    smtp_host: str | None = None
    smtp_port: int = 465
    smtp_starttls: bool = False
    smtp_username: str | None = None
    smtp_password: str | None = None
    smtp_from: str | None = None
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

    def review_code_for(self, email: str) -> SecretStr | None:
        # 三项配置必须同时有效。审核邮箱只支持完整匹配，不接受域名或通配符。
        if not email or self.app_review_business_id < 60000:
            return None
        if self.app_review_email.strip().lower() != email.strip().lower():
            return None
        if not re.fullmatch(r"[0-9]{6}", self.app_review_code.get_secret_value()):
            return None
        return self.app_review_code

    def registration_code_for(self, email: str) -> SecretStr | None:
        # 演示注册只开放给审核邮箱本人的 Gmail 子地址，不能通过配置授权任意邮箱。
        deadline = self.app_review_registration_until
        if deadline is None or deadline.tzinfo is None or datetime.now(UTC) >= deadline:
            return None
        primary = self.app_review_email.strip().lower()
        name, _, domain = primary.partition("@")
        if not name or domain != "gmail.com" or "+" in name:
            return None
        address = email.strip().lower()
        if address not in (f"{name}+review1@gmail.com", f"{name}+review2@gmail.com"):
            return None
        for allowed in self.app_review_registration_emails.split(","):
            if address == allowed.strip().lower():
                return self.review_code_for(primary)
        return None


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
