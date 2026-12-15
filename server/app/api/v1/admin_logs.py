from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.schemas.admin_logs import (
    ApiEndpointResponse,
    ApiLogStatusGroup,
    ApiRequestLogPageResponse,
    ApiRequestLogStatsResponse,
)
from app.services.admin_logs import (
    ApiRequestLogFilters,
    get_api_request_log_stats,
    list_api_endpoints,
    list_api_request_logs,
)


router = APIRouter()


@router.get(
    "",
    response_model=ApiRequestLogPageResponse,
    summary="查询接口调用日志",
)
async def get_api_request_logs(
    db: Annotated[AsyncSession, Depends(get_db)],
    status_group: Annotated[ApiLogStatusGroup, Query(alias="statusGroup")] = "all",
    method: Annotated[
        Literal["DELETE", "GET", "PATCH", "POST", "PUT"] | None,
        Query(),
    ] = None,
    endpoint_id: Annotated[int | None, Query(alias="endpointId", ge=1)] = None,
    user_query: Annotated[
        str | None,
        Query(alias="user", min_length=1, max_length=200),
    ] = None,
    path_query: Annotated[
        str | None,
        Query(alias="path", min_length=1, max_length=500),
    ] = None,
    min_duration_ms: Annotated[
        int | None,
        Query(alias="minDurationMs", ge=0, le=3_600_000),
    ] = None,
    started_after: Annotated[
        datetime | None,
        Query(alias="startedAfter"),
    ] = None,
    started_before: Annotated[
        datetime | None,
        Query(alias="startedBefore"),
    ] = None,
    cursor: Annotated[str | None, Query(max_length=500)] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
) -> ApiRequestLogPageResponse:
    try:
        return await list_api_request_logs(
            db,
            ApiRequestLogFilters(
                status_group=status_group,
                method=method,
                endpoint_id=endpoint_id,
                user_query=user_query,
                path_query=path_query,
                min_duration_ms=min_duration_ms,
                started_after=started_after,
                started_before=started_before,
                cursor=cursor,
                limit=limit,
            ),
        )
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(error),
        ) from error


@router.get(
    "/stats",
    response_model=ApiRequestLogStatsResponse,
    summary="获取接口日志统计",
)
async def get_api_log_stats(
    db: Annotated[AsyncSession, Depends(get_db)],
) -> ApiRequestLogStatsResponse:
    return await get_api_request_log_stats(db)


@router.get(
    "/endpoints",
    response_model=list[ApiEndpointResponse],
    summary="获取接口中文目录",
)
async def get_api_endpoints(
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[ApiEndpointResponse]:
    return await list_api_endpoints(db)
