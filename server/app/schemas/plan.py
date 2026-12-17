from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, field_validator, model_validator


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.capitalize() for part in rest)


class PlanUserResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    business_id: int = Field(description="用户公开业务编号。")
    name: str | None = Field(description="用户展示名称。")
    avatar_url: str | None = Field(description="用户头像地址。")


class PlanInviteeResponse(PlanUserResponse):
    pass


class CreatePlanRequest(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    title: str | None = Field(default=None, max_length=120)
    address: str | None = Field(default=None, max_length=300)
    cover_jpeg_base64: str | None = Field(default=None, max_length=2097152, repr=False)
    access_mode: Literal["invitation", "public"]
    capacity: int = Field(ge=2, le=20)
    invited_business_ids: list[int] = Field(default_factory=list, max_length=20)
    starts_at: AwareDatetime
    city_code: str | None = Field(default=None, min_length=1, max_length=50)
    city_name: str | None = Field(default=None, min_length=1, max_length=100)
    area_name: str | None = Field(default=None, max_length=100)
    venue_name: str | None = Field(default=None, max_length=120)
    price_min: str = Field(default="25", pattern=r"^\d+(\.\d{1,2})?$")
    price_max: str = Field(default="40", pattern=r"^\d+(\.\d{1,2})?$")
    currency_code: str = Field(default="USD", pattern=r"^[A-Z]{3}$")

    @field_validator("invited_business_ids")
    @classmethod
    def invited_business_ids_are_unique(cls, value: list[int]) -> list[int]:
        if len(value) != len(set(value)):
            raise ValueError("invitedBusinessIds must be unique")
        return value

    @model_validator(mode="after")
    def exactly_one_city_source(self) -> "CreatePlanRequest":
        has_city_code = self.city_code is not None
        has_city_name = self.city_name is not None
        if has_city_code == has_city_name:
            raise ValueError("Provide exactly one of cityCode or cityName")
        if len(self.invited_business_ids) + 1 > self.capacity:
            raise ValueError("capacity must include the host and all invitees")
        if self.access_mode == "invitation" and not self.invited_business_ids:
            raise ValueError("Invitation dinners require at least one invitee")
        if self.access_mode == "public" and self.invited_business_ids:
            raise ValueError("Public dinners do not accept invitees during creation")
        return self


class PlanEditRequest(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, str_strip_whitespace=True, extra="forbid")

    version: int = Field(ge=1)
    title: str = Field(min_length=1, max_length=120)
    venue_name: str = Field(max_length=120)
    address: str | None = Field(default=None, max_length=300)
    starts_at: AwareDatetime
    price_min: str | None = Field(default=None, pattern=r"^\d{1,8}(\.\d{1,2})?$")
    price_max: str | None = Field(default=None, pattern=r"^\d{1,8}(\.\d{1,2})?$")
    cover_jpeg_base64: str | None = Field(default=None, max_length=2097152, repr=False)


class AdditionalInvitations(BaseModel):
    invited_business_ids: list[int] = Field(alias="invitedBusinessIds", min_length=1, max_length=19)


class DinnerFeedback(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    topic: Literal["overall", "restaurant", "conversation", "organization"]
    text: str = Field(min_length=1, max_length=1000)


class CreatePlanResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: UUID


class CreatePlanReportRequest(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    category: Literal["inappropriate", "harassment", "scam", "other"]
    details: str | None = Field(default=None, max_length=2000)

    @field_validator("details")
    @classmethod
    def normalize_details(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None


class CreatePlanReportResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: int
    status: Literal["submitted"]


class SentInvitationUserResponse(PlanUserResponse):
    status: Literal["pending", "accepted", "declined", "cancelled"]


class SentInvitationDetailResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: UUID
    title: str
    starts_at: datetime
    city: str
    capacity: int
    invitees: list[SentInvitationUserResponse]


class PlanDetailUserResponse(PlanUserResponse):
    relationship: str | None = Field(default=None, description="当前用户与该同桌的饭后联系状态。")
    is_host: bool = Field(description="该用户是否为计划 Host。")
    is_viewer: bool = Field(description="是否为当前登录用户。")
    attendance_confirmed_at: datetime | None = Field(description="用户确认参加时间。")
    checked_in_at: datetime | None = Field(description="用户签到时间。")


class DiscoverPlanResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: UUID = Field(description="计划公开 ID。")
    kind: str = Field(description="计划类型。")
    title: str = Field(description="计划标题。")
    description: str | None = Field(description="计划介绍。")
    has_uploaded_cover: bool = False
    cover_image_url: str | None = Field(description="卡片背景图地址。")
    country_code: str = Field(description="位置所属国家的 ISO 3166-1 alpha-2 编码。")
    city_code: str = Field(description="用于发现页筛选的城市编码。")
    city: str = Field(description="发现页显示城市。")
    area_name: str | None = Field(description="发现页显示区域。")
    address: str | None = Field(description="场所地址。")
    venue_name: str = Field(description="场所名称。")
    starts_at: datetime = Field(description="计划开始时间。")
    ends_at: datetime | None = Field(description="计划结束时间。")
    capacity: int = Field(description="计划总人数。")
    active_user_count: int = Field(description="当前有效关联用户数。")
    remaining_capacity: int = Field(description="剩余人数。")
    join_policy: str = Field(description="加入方式。")
    price_min: str | None = Field(description="人均最低预计价格。")
    price_max: str | None = Field(description="人均最高预计价格。")
    currency_code: str | None = Field(description="价格币种。")
    interest_codes: list[str] = Field(description="计划主题代码。")
    dietary_codes: list[str] = Field(description="当前参与者的饮食偏好代码。")
    social_codes: list[str] = Field(description="当前参与者的社交偏好代码。")
    users: list[PlanUserResponse] = Field(description="计划关联的展示用户。")


class MyPlanResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: UUID = Field(description="计划公开 ID。")
    title: str = Field(description="计划标题。")
    has_uploaded_cover: bool = False
    cover_image_url: str | None = Field(description="列表卡片背景图地址。")
    starts_at: datetime = Field(description="计划开始时间。")
    area_name: str | None = Field(description="计划所在区域。")
    venue_name: str = Field(description="计划场所名称。")
    host_name: str | None = Field(description="Host 展示名称。")
    city: str | None = None
    city_code: str | None = None
    viewer_invited: bool = False
    category: str = Field(description="upcoming、invitations 或 past。")
    status: str = Field(description="计划生命周期状态。")
    join_policy: str = Field(description="计划加入方式。")
    viewer_is_host: bool = Field(description="当前用户是否为计划 Host。")
    viewer_membership_status: str | None = Field(description="当前用户成员状态。")


class PlanDetailResponse(BaseModel):
    join_policy: str
    version: int
    can_edit: bool
    can_invite: bool
    can_cancel_dinner: bool
    invitees: list[SentInvitationUserResponse] = Field(default_factory=list)
    feedback: DinnerFeedback | None = None
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    id: UUID = Field(description="计划公开 ID。")
    kind: str = Field(description="计划类型。")
    title: str = Field(description="计划标题。")
    description: str | None = Field(description="计划介绍。")
    has_uploaded_cover: bool = False
    cover_image_url: str | None = Field(description="详情页背景图地址。")
    status: str = Field(description="计划生命周期状态。")
    display_state: str = Field(description="当前用户对应的详情展示状态。")
    country_code: str = Field(description="位置所属国家编码。")
    city_code: str = Field(description="城市编码。")
    city: str = Field(description="城市名称。")
    area_name: str | None = Field(description="区域名称。")
    venue_name: str | None = Field(description="有权限时返回餐厅名称。")
    address: str | None = Field(description="有权限时返回餐厅地址。")
    venue_details_visible: bool = Field(description="是否可以展示餐厅详情。")
    restaurant_booked_at: datetime | None = Field(description="Host 标记餐厅已预订的时间。")
    starts_at: datetime = Field(description="计划开始时间。")
    ends_at: datetime | None = Field(description="计划结束时间。")
    capacity: int = Field(description="计划总人数。")
    active_user_count: int = Field(description="当前有效成员数。")
    remaining_capacity: int = Field(description="剩余人数。")
    price_min: str | None = Field(description="人均最低预计价格。")
    price_max: str | None = Field(description="人均最高预计价格。")
    currency_code: str | None = Field(description="价格币种。")
    viewer_membership_status: str | None = Field(description="当前用户成员状态。")
    viewer_is_host: bool = Field(description="当前用户是否为计划 Host。")
    viewer_checked_in_at: datetime | None = Field(description="当前用户签到时间。")
    viewer_attendance_confirmed_at: datetime | None = Field(
        description="当前用户确认参加时间。"
    )
    all_members_attendance_confirmed: bool = Field(
        description="所有普通成员是否均已确认参加；Host 视为默认参加。"
    )
    can_join: bool = Field(description="当前用户是否可以加入。")
    can_confirm_attendance: bool = Field(description="当前用户是否可以确认参加。")
    can_cancel_membership: bool = Field(description="当前用户是否可以取消席位。")
    can_check_in: bool = Field(description="当前用户是否可以签到。")
    can_finish: bool = Field(description="当前用户是否可以结束餐局。")
    can_mark_restaurant_booked: bool = Field(
        description="当前用户是否可以标记餐厅已预订。"
    )
    users: list[PlanDetailUserResponse] = Field(description="详情页成员列表。")
