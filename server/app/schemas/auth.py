import re
from datetime import date

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas.profile import ConfirmedProfileRequest


_EMAIL_PATTERN = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.capitalize() for part in rest)


def normalize_email(value: str) -> str:
    normalized = value.strip().lower()
    if len(normalized) > 320 or not _EMAIL_PATTERN.fullmatch(normalized):
        raise ValueError("Invalid email address")
    return normalized


class EmailCodeRequest(BaseModel):
    email: str = Field(description="用于接收一次性验证码的邮箱地址。")

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        return normalize_email(value)


class EmailCodeResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=lambda value: _to_camel(value), populate_by_name=True
    )

    sent: bool = Field(default=True, description="验证码发送请求是否已受理。")
    retry_after_seconds: int = Field(description="再次发送验证码前需要等待的秒数。")
    expires_in_seconds: int = Field(description="本次验证码剩余有效秒数。")


class EmailSessionRequest(BaseModel):
    email: str = Field(description="登录邮箱地址。")
    code: str = Field(
        pattern=r"^[0-9]{6}$",
        description="邮箱收到的一次性验证码。",
    )

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        return normalize_email(value)


class AppleSessionRequest(BaseModel):
    model_config = ConfigDict(
        alias_generator=lambda value: _to_camel(value), populate_by_name=True
    )

    identity_token: str = Field(min_length=1, max_length=8192)
    authorization_code: str = Field(min_length=1, max_length=4096)
    nonce: str = Field(pattern=r"^[a-f0-9]{64}$")
    full_name: str | None = Field(default=None, max_length=50)

    @field_validator("full_name")
    @classmethod
    def trim_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None


class PendingRegistration(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    registration_token: str
    expires_in_seconds: int
    draft_key: str
    suggested_name: str | None = None


class CompleteRegistrationRequest(BaseModel):
    registration_token: str = Field(alias="registrationToken", pattern=r"^[a-f0-9]{64}$")
    profile: ConfirmedProfileRequest


class CurrentUserInterestResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=lambda value: _to_camel(value), populate_by_name=True
    )

    code: str = Field(description="稳定的兴趣代码。")
    name: str = Field(description="本地化后的兴趣名称。")
    icon_url: str | None = Field(description="由服务端托管的兴趣图标地址。")


class CurrentUserResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=lambda value: _to_camel(value), populate_by_name=True
    )

    business_id: int = Field(description="面向用户公开的业务编号。")
    email: str | None = Field(description="当前用户的登录邮箱。")
    status: str = Field(description="当前用户的账号状态。")
    name: str | None = Field(description="用户展示名称。")
    birth_date: date | None = Field(description="用户出生日期。")
    bio: str | None = Field(description="用户个人简介。")
    avatar_url: str | None = Field(description="用户头像地址。")
    city_code: str | None = Field(description="用户所在城市代码。")
    city_name: str | None = Field(default=None, description="本地化后的城市名称。")
    interests: list[CurrentUserInterestResponse] = Field(
        default_factory=list,
        description="当前用户已选择的兴趣。",
    )
    balance_coins: int = Field(default=0, ge=0, description="当前用户的金币余额。")
    dinner_notifications: bool = True
    private_dinner_history: bool = Field(description="在个人资料页隐藏共同饭局的明细。")
    profile_completed: bool = Field(description="用户资料是否已填写完整。")


class EmailSessionResponse(BaseModel):
    token: str = Field(description="后续请求使用的 Bearer Token。")
    user: CurrentUserResponse = Field(description="本次登录对应的用户信息。")
