from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    parts = value.split("_")
    return parts[0] + "".join(part.title() for part in parts[1:])


class FriendPersonResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    business_id: int
    name: str
    avatar_url: str | None
    interest_name: str | None
    interest_icon_url: str | None
    relationship: str = Field(
        description="friend、none、incoming_request、outgoing_request 或 blocked。"
    )


class FriendRequestResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    requester: FriendPersonResponse


class FriendProfileInterestResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    name: str
    icon_url: str | None


class FriendProfileResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    business_id: int
    name: str
    avatar_url: str | None
    age: int | None
    city_name: str | None
    bio: str | None
    relationship: str = Field(
        description="friend、none、incoming_request、outgoing_request 或 blocked。"
    )
    dinners_together: int
    interests: list[FriendProfileInterestResponse]


class FriendsOverviewResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    friends: list[FriendPersonResponse]
    recent_tablemates: list[FriendPersonResponse]
    incoming_requests: list[FriendRequestResponse]


class UserReportRequest(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    category: str = Field(pattern="^(inappropriate|harassment|scam|other)$")
    details: str | None = Field(default=None, max_length=2000)
