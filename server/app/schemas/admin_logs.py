from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.title() for part in rest)


class AdminLogSchema(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)


class ApiEndpointResponse(AdminLogSchema):
    id: int
    endpoint_code: str
    method: str
    route_template: str
    name_zh: str
    module: str


class ApiRequestLogResponse(AdminLogSchema):
    id: int
    request_id: UUID
    trace_id: str | None
    method: str
    route_template: str
    request_path: str
    query_params: dict[str, object]
    response_status: int
    duration_ms: int
    client_ip: str | None
    user_agent: str | None
    error_type: str | None
    error_message: str | None
    started_at: datetime
    completed_at: datetime
    endpoint_id: int | None
    endpoint_code: str | None
    endpoint_name_zh: str
    module: str
    user_id: int | None
    user_email: str | None
    user_nickname: str | None


class ApiRequestLogPageResponse(AdminLogSchema):
    items: list[ApiRequestLogResponse]
    next_cursor: str | None


class ApiRequestLogStatsResponse(AdminLogSchema):
    total_requests: int
    client_error_requests: int
    server_error_requests: int
    average_duration_ms: float
    p95_duration_ms: float
    slow_request_threshold_ms: int = Field(default=1000)


ApiLogStatusGroup = Literal["all", "2xx", "3xx", "4xx", "5xx"]
