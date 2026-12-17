from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.title() for part in rest)


class ModerationSchema(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)


class AppealCreateRequest(ModerationSchema):
    reason: str = Field(min_length=10, max_length=4000)


class AppealResponse(ModerationSchema):
    id: int
    status: str
    reason: str
    review_note: str | None
    created_at: datetime
    reviewed_at: datetime | None


class AppealReviewRequest(ModerationSchema):
    decision: Literal["under_review", "upheld", "denied"]
    review_note: str | None = Field(default=None, max_length=4000)


class SafetyEventCreateRequest(ModerationSchema):
    category: Literal["threat", "harassment", "offline_incident", "self_harm", "other"]
    details: str = Field(min_length=10, max_length=8000)


class SafetyEventResponse(ModerationSchema):
    id: int
    category: str
    severity: str
    status: str
    details: str
    assigned_to: str | None
    resolution_note: str | None
    created_at: datetime
    resolved_at: datetime | None


class SafetyEventUpdateRequest(ModerationSchema):
    status: Literal["triaged", "escalated", "resolved", "closed"]
    severity: Literal["low", "medium", "high", "critical"]
    assigned_to: str | None = Field(default=None, max_length=100)
    resolution_note: str | None = Field(default=None, max_length=4000)


class ReportReviewRequest(ModerationSchema):
    status: Literal["under_review", "resolved", "dismissed"]
    resolution_note: str | None = Field(default=None, max_length=2000)


class ModerationReportResponse(ModerationSchema):
    reference: str
    kind: Literal["user", "plan"]
    reporter_user_id: int
    subject_reference: str
    category: str
    details: str | None
    status: str
    resolution_note: str | None
    created_at: datetime
    reviewed_at: datetime | None


class AccountActionRequest(ModerationSchema):
    action: Literal["restrict", "suspend", "reinstate"]
    reason: str = Field(min_length=3, max_length=4000)
    source_type: str | None = Field(default=None, max_length=50)
    source_reference: str | None = Field(default=None, max_length=255)


class AccountActionResponse(ModerationSchema):
    user_id: int
    status: str
    action: str


class SupportCreate(ModerationSchema):
    model_config = ConfigDict(str_strip_whitespace=True)
    message: str = Field(min_length=1, max_length=2000)


class SupportReply(ModerationSchema):
    model_config = ConfigDict(str_strip_whitespace=True)
    reply: str = Field(min_length=1, max_length=4000)


class SupportResponse(ModerationSchema):
    model_config = ConfigDict(from_attributes=True)
    id: int
    message: str
    created_at: datetime
    reply: str | None
    replied_at: datetime | None
