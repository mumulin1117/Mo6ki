import base64
import binascii
import json
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

from sqlalchemy import and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.identity import Profile, User
from app.models.observability import ApiEndpointCatalog, ApiRequestLog
from app.schemas.admin_logs import (
    ApiEndpointResponse,
    ApiLogStatusGroup,
    ApiRequestLogPageResponse,
    ApiRequestLogResponse,
    ApiRequestLogStatsResponse,
)


@dataclass(frozen=True, slots=True)
class ApiRequestLogFilters:
    status_group: ApiLogStatusGroup = "all"
    method: str | None = None
    endpoint_id: int | None = None
    user_query: str | None = None
    path_query: str | None = None
    min_duration_ms: int | None = None
    started_after: datetime | None = None
    started_before: datetime | None = None
    cursor: str | None = None
    limit: int = 50


def _encode_cursor(started_at: datetime, log_id: int) -> str:
    payload = json.dumps(
        {"startedAt": started_at.isoformat(), "id": log_id},
        separators=(",", ":"),
    ).encode()
    return base64.urlsafe_b64encode(payload).decode().rstrip("=")


def _decode_cursor(cursor: str) -> tuple[datetime, int]:
    try:
        padding = "=" * (-len(cursor) % 4)
        payload = json.loads(base64.urlsafe_b64decode(cursor + padding))
        started_at = datetime.fromisoformat(payload["startedAt"])
        if started_at.tzinfo is None:
            started_at = started_at.replace(tzinfo=timezone.utc)
        return started_at, int(payload["id"])
    except (
        binascii.Error,
        KeyError,
        TypeError,
        ValueError,
        json.JSONDecodeError,
    ) as error:
        raise ValueError("Invalid request-log cursor") from error


def _status_bounds(status_group: ApiLogStatusGroup) -> tuple[int, int] | None:
    if status_group == "2xx":
        return 200, 299
    if status_group == "3xx":
        return 300, 399
    if status_group == "4xx":
        return 400, 499
    if status_group == "5xx":
        return 500, 599
    return None


async def list_api_endpoints(db: AsyncSession) -> list[ApiEndpointResponse]:
    records = (
        await db.execute(
            select(ApiEndpointCatalog)
            .where(ApiEndpointCatalog.is_active.is_(True))
            .order_by(
                ApiEndpointCatalog.module,
                ApiEndpointCatalog.name_zh,
                ApiEndpointCatalog.method,
            )
        )
    ).scalars()
    return [
        ApiEndpointResponse(
            id=record.id,
            endpoint_code=record.endpoint_code,
            method=record.method,
            route_template=record.route_template,
            name_zh=record.name_zh,
            module=record.module,
        )
        for record in records
    ]


async def list_api_request_logs(
    db: AsyncSession,
    filters: ApiRequestLogFilters,
) -> ApiRequestLogPageResponse:
    statement = (
        select(ApiRequestLog, ApiEndpointCatalog, User, Profile)
        .outerjoin(
            ApiEndpointCatalog,
            ApiEndpointCatalog.id == ApiRequestLog.endpoint_id,
        )
        .outerjoin(User, User.id == ApiRequestLog.user_id)
        .outerjoin(Profile, Profile.user_id == User.id)
    )

    bounds = _status_bounds(filters.status_group)
    if bounds is not None:
        statement = statement.where(
            ApiRequestLog.response_status.between(bounds[0], bounds[1])
        )
    if filters.method is not None:
        statement = statement.where(ApiRequestLog.method == filters.method)
    if filters.endpoint_id is not None:
        statement = statement.where(ApiRequestLog.endpoint_id == filters.endpoint_id)
    if filters.min_duration_ms is not None:
        statement = statement.where(
            ApiRequestLog.duration_ms >= filters.min_duration_ms
        )
    if filters.started_after is not None:
        statement = statement.where(ApiRequestLog.started_at >= filters.started_after)
    if filters.started_before is not None:
        statement = statement.where(ApiRequestLog.started_at < filters.started_before)
    if filters.path_query:
        pattern = f"%{filters.path_query}%"
        statement = statement.where(
            or_(
                ApiRequestLog.request_path.ilike(pattern),
                ApiRequestLog.route_template.ilike(pattern),
                ApiEndpointCatalog.name_zh.ilike(pattern),
            )
        )
    if filters.user_query:
        normalized = filters.user_query.strip()
        pattern = f"%{normalized}%"
        user_conditions = [
            ApiRequestLog.user_email_snapshot.ilike(pattern),
            ApiRequestLog.user_nickname_snapshot.ilike(pattern),
            User.email.ilike(pattern),
            Profile.name.ilike(pattern),
        ]
        if normalized.isdigit():
            user_conditions.append(User.id == int(normalized))
        statement = statement.where(or_(*user_conditions))
    if filters.cursor:
        cursor_started_at, cursor_id = _decode_cursor(filters.cursor)
        statement = statement.where(
            or_(
                ApiRequestLog.started_at < cursor_started_at,
                and_(
                    ApiRequestLog.started_at == cursor_started_at,
                    ApiRequestLog.id < cursor_id,
                ),
            )
        )

    rows = (
        await db.execute(
            statement.order_by(
                ApiRequestLog.started_at.desc(),
                ApiRequestLog.id.desc(),
            ).limit(filters.limit + 1)
        )
    ).all()
    has_next_page = len(rows) > filters.limit
    visible_rows = rows[: filters.limit]
    items = [
        ApiRequestLogResponse(
            id=log.id,
            request_id=log.request_id,
            trace_id=log.trace_id,
            method=log.method,
            route_template=log.route_template,
            request_path=log.request_path,
            query_params=log.query_params,
            response_status=log.response_status,
            duration_ms=log.duration_ms,
            client_ip=log.client_ip,
            user_agent=log.user_agent,
            error_type=log.error_type,
            error_message=log.error_message,
            started_at=log.started_at,
            completed_at=log.completed_at,
            endpoint_id=endpoint.id if endpoint else None,
            endpoint_code=endpoint.endpoint_code if endpoint else None,
            endpoint_name_zh=endpoint.name_zh if endpoint else "未登记接口",
            module=endpoint.module if endpoint else "其他",
            user_id=user.id if user else None,
            user_email=(
                log.user_email_snapshot
                or (str(user.email) if user and user.email else None)
            ),
            user_nickname=(
                log.user_nickname_snapshot
                or (profile.name if profile else None)
            ),
        )
        for log, endpoint, user, profile in visible_rows
    ]
    next_cursor = None
    if has_next_page and items:
        last_log = visible_rows[-1][0]
        next_cursor = _encode_cursor(last_log.started_at, last_log.id)
    return ApiRequestLogPageResponse(items=items, next_cursor=next_cursor)


async def get_api_request_log_stats(
    db: AsyncSession,
) -> ApiRequestLogStatsResponse:
    started_after = datetime.now(timezone.utc) - timedelta(hours=24)
    row = (
        await db.execute(
            select(
                func.count(ApiRequestLog.id),
                func.count(ApiRequestLog.id).filter(
                    ApiRequestLog.response_status.between(400, 499)
                ),
                func.count(ApiRequestLog.id).filter(
                    ApiRequestLog.response_status >= 500
                ),
                func.coalesce(func.avg(ApiRequestLog.duration_ms), 0),
                func.coalesce(
                    func.percentile_cont(0.95).within_group(
                        ApiRequestLog.duration_ms
                    ),
                    0,
                ),
            ).where(ApiRequestLog.started_at >= started_after)
        )
    ).one()
    return ApiRequestLogStatsResponse(
        total_requests=int(row[0]),
        client_error_requests=int(row[1]),
        server_error_requests=int(row[2]),
        average_duration_ms=round(float(row[3]), 1),
        p95_duration_ms=round(float(row[4]), 1),
    )
