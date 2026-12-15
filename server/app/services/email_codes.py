import logging
from typing import Protocol

from redis.asyncio import Redis

from app.core.config import settings
from app.core.security import constant_time_equal, generate_email_code


logger = logging.getLogger(__name__)


class EmailCodeSender(Protocol):
    async def send(self, email: str, code: str) -> None: ...


class DevelopmentEmailCodeSender:
    """Replace this adapter with the production email provider implementation."""

    async def send(self, email: str, code: str) -> None:
        logger.info("Development email code sent to %s: %s", email, code)


email_code_sender: EmailCodeSender = DevelopmentEmailCodeSender()


def _redis_key(email: str) -> str:
    return f"moki:email_code:{email}"


async def send_email_code(redis: Redis, email: str) -> None:
    code = generate_email_code()
    await redis.set(_redis_key(email), code, ex=settings.email_code_ttl_seconds)
    try:
        await email_code_sender.send(email, code)
    except Exception:
        # Do not leave a valid code behind when delivery itself failed.
        await redis.delete(_redis_key(email))
        raise


async def verify_email_code(redis: Redis, email: str, submitted_code: str) -> bool:
    universal_code = settings.email_universal_code
    if universal_code and constant_time_equal(submitted_code, universal_code):
        return True

    stored_code = await redis.get(_redis_key(email))
    return stored_code is not None and constant_time_equal(submitted_code, stored_code)
