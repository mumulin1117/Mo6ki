from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from redis.asyncio import Redis
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.redis import get_redis
from app.db.session import get_db


router = APIRouter()


class LiveResponse(BaseModel):
    status: Literal["ok"] = Field(description="API 进程状态。")


class ReadyResponse(BaseModel):
    status: Literal["ready"] = Field(description="服务就绪状态。")
    database: Literal["ok"] = Field(description="数据库连接状态。")
    redis: Literal["ok"] = Field(description="Redis 连接状态。")


@router.get(
    "/live",
    response_model=LiveResponse,
    summary="检查服务是否存活",
    description="检查 API 进程是否正在运行，不检查数据库或 Redis。",
)
async def live() -> LiveResponse:
    return LiveResponse(status="ok")


@router.get(
    "/ready",
    response_model=ReadyResponse,
    summary="检查服务是否就绪",
    description="检查 API 进程是否能够正常连接数据库和 Redis。",
)
async def ready(
    database: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ReadyResponse:
    try:
        await database.execute(text("select 1"))
        await redis.ping()
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail={"code": "service_not_ready"},
        ) from exc

    return ReadyResponse(status="ready", database="ok", redis="ok")
