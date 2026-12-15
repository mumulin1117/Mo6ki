from collections.abc import AsyncIterator

from redis.asyncio import Redis

from app.core.config import settings


redis_client = Redis.from_url(
    settings.redis_url,
    encoding="utf-8",
    decode_responses=True,
    health_check_interval=30,
)


async def get_redis() -> AsyncIterator[Redis]:
    yield redis_client


async def close_redis() -> None:
    await redis_client.aclose()
