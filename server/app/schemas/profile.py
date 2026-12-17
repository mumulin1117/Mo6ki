import re
from datetime import date

from pydantic import BaseModel, ConfigDict, Field, StrictBool, field_validator


_INTEREST_CODE_PATTERN = re.compile(r"^[a-z0-9][a-z0-9_-]{0,49}$")


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.capitalize() for part in rest)


class NotificationPreference(BaseModel):
    enabled: StrictBool


class DinnerPrivacyRequest(BaseModel):
    private_dinner_history: StrictBool = Field(alias="privateDinnerHistory")


class ProfileBasicsRequest(BaseModel):
    name: str = Field(min_length=1, max_length=50, description="用户展示名称。")
    birth_date: date = Field(description="用户出生日期，用户必须年满 18 周岁。")
    interest_codes: list[str] = Field(
        default_factory=list,
        max_length=5,
        description="最多五个兴趣标签代码。",
    )

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Display name cannot be blank")
        return normalized

    @field_validator("birth_date")
    @classmethod
    def validate_minimum_age(cls, value: date) -> date:
        today = date.today()
        try:
            eighteenth_birthday = value.replace(year=value.year + 18)
        except ValueError:
            eighteenth_birthday = value.replace(
                year=value.year + 18,
                month=2,
                day=28,
            )
        if eighteenth_birthday > today:
            raise ValueError("You must be 18 or older")
        return value


class PreferenceOptionResponse(BaseModel):
    code: str
    name: str
    description: str | None


class ProfilePreferenceCatalogResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=_to_camel,
        populate_by_name=True,
    )

    meal_price_preferences: list[PreferenceOptionResponse]
    dietary_preferences: list[PreferenceOptionResponse]
    food_restrictions: list[PreferenceOptionResponse]
    languages: list[PreferenceOptionResponse]
    social_preferences: list[PreferenceOptionResponse]


class ProfileSetupRequest(ProfileBasicsRequest):
    meal_price_code: str
    dietary_code: str
    food_restriction_codes: list[str] = Field(default_factory=list)
    food_restriction_notes: str | None = Field(default=None, max_length=300)
    language_codes: list[str] = Field(min_length=1)
    social_code: str

    @field_validator(
        "meal_price_code",
        "dietary_code",
        "social_code",
    )
    @classmethod
    def validate_single_code(cls, value: str) -> str:
        if not _INTEREST_CODE_PATTERN.fullmatch(value):
            raise ValueError("Invalid preference code")
        return value

    @field_validator("food_restriction_codes", "language_codes")
    @classmethod
    def validate_code_list(cls, value: list[str]) -> list[str]:
        if len(value) != len(set(value)):
            raise ValueError("Preference codes must be unique")
        if any(not _INTEREST_CODE_PATTERN.fullmatch(code) for code in value):
            raise ValueError("Invalid preference code")
        return value

    @field_validator("food_restriction_notes")
    @classmethod
    def normalize_notes(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None

    @field_validator("interest_codes")
    @classmethod
    def validate_interest_codes(cls, value: list[str]) -> list[str]:
        if len(value) != len(set(value)):
            raise ValueError("Interest codes must be unique")
        if any(not _INTEREST_CODE_PATTERN.fullmatch(code) for code in value):
            raise ValueError("Invalid interest code")
        return value


class ConfirmedProfileRequest(ProfileSetupRequest):
    rules_accepted: StrictBool = Field(alias="rulesAccepted")
    rules_version: str = Field(alias="rulesVersion", max_length=32)

    @field_validator("rules_accepted")
    @classmethod
    def require_acceptance(cls, accepted: bool) -> bool:
        if not accepted:
            raise ValueError("Community rules must be accepted")
        return accepted

    @field_validator("rules_version")
    @classmethod
    def current_rules(cls, version: str) -> str:
        if version != "2026-12-16":
            raise ValueError("Community rules have changed")
        return version


class CurrentProfilePreferencesResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=_to_camel,
        populate_by_name=True,
    )

    meal_price_code: str
    dietary_code: str
    food_restriction_codes: list[str] = Field(default_factory=list)
    food_restriction_notes: str | None = None
    language_codes: list[str]
    interest_codes: list[str] = Field(default_factory=list)
    social_code: str


class ProfilePreferencesUpdateRequest(BaseModel):
    model_config = ConfigDict(
        alias_generator=_to_camel,
        populate_by_name=True,
    )

    meal_price_code: str
    dietary_code: str
    food_restriction_codes: list[str] = Field(default_factory=list)
    food_restriction_notes: str | None = Field(default=None, max_length=300)
    language_codes: list[str] = Field(min_length=1)
    interest_codes: list[str] = Field(default_factory=list, max_length=5)
    social_code: str

    @field_validator("meal_price_code", "dietary_code", "social_code")
    @classmethod
    def validate_single_code(cls, value: str) -> str:
        if not _INTEREST_CODE_PATTERN.fullmatch(value):
            raise ValueError("Invalid preference code")
        return value

    @field_validator(
        "food_restriction_codes",
        "language_codes",
        "interest_codes",
    )
    @classmethod
    def validate_code_list(cls, value: list[str]) -> list[str]:
        if len(value) != len(set(value)):
            raise ValueError("Preference codes must be unique")
        if any(not _INTEREST_CODE_PATTERN.fullmatch(code) for code in value):
            raise ValueError("Invalid preference code")
        return value

    @field_validator("food_restriction_notes")
    @classmethod
    def normalize_notes(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None


class ProfileEditRequest(BaseModel):
    model_config = ConfigDict(
        alias_generator=_to_camel,
        populate_by_name=True,
    )

    name: str = Field(min_length=1, max_length=50, description="用户展示名称。")
    bio: str | None = Field(default=None, max_length=500, description="用户个人简介。")
    interest_codes: list[str] = Field(
        default_factory=list,
        max_length=5,
        description="最多五个兴趣标签代码。",
    )

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Display name cannot be blank")
        return normalized

    @field_validator("bio")
    @classmethod
    def normalize_bio(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None

    @field_validator("interest_codes")
    @classmethod
    def validate_interest_codes(cls, value: list[str]) -> list[str]:
        if len(value) != len(set(value)):
            raise ValueError("Interest codes must be unique")
        if any(not _INTEREST_CODE_PATTERN.fullmatch(code) for code in value):
            raise ValueError("Invalid interest code")
        return value
