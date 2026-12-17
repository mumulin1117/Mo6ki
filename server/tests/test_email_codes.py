from unittest.mock import AsyncMock, Mock

import pytest
from pydantic import SecretStr

from app.core.config import settings
from app.services import email_codes


@pytest.mark.asyncio
async def test_review_code_is_scoped_and_never_sent_or_stored(monkeypatch: pytest.MonkeyPatch) -> None:
    email = "review@example.com"
    monkeypatch.setattr(settings, "app_review_email", " Review@Example.com ")
    monkeypatch.setattr(settings, "app_review_business_id", 60001)
    monkeypatch.setattr(settings, "app_review_code", SecretStr("012345"))
    deliver = Mock()
    monkeypatch.setattr(email_codes, "_deliver", deliver)
    redis = AsyncMock()
    redis.set.return_value = True
    redis.eval.return_value = 1
    await email_codes.send_email_code(redis, email)
    deliver.assert_not_called()
    assert "012345" not in redis.eval.call_args.args
    assert redis.eval.call_args.args[-2] == "review"

    redis.eval.return_value = "code_invalid"
    assert await email_codes.verify_email_code(redis, email, "000000") == "code_invalid"
    assert redis.eval.call_args.args[-1] == "invalid"
    redis.eval.return_value = "verified"
    assert await email_codes.verify_email_code(redis, email, "012345") == "review_verified"
    assert redis.eval.call_args.args[-1] == "review"
    review_key = redis.eval.call_args.args[-2]

    redis.eval.return_value = "code_expired"
    assert await email_codes.verify_email_code(redis, "other@example.com", "012345") == "code_expired"
    assert redis.eval.call_args.args[-1] == "012345"
    monkeypatch.setattr(settings, "app_review_business_id", 0)
    assert await email_codes.verify_email_code(redis, email, "012345") == "code_expired"
    assert redis.eval.call_args.args[-2] != review_key


@pytest.mark.asyncio
async def test_send_starts_cooldown_and_saves_only_after_delivery(monkeypatch: pytest.MonkeyPatch) -> None:
    redis = AsyncMock()
    redis.set.return_value = True
    redis.eval.return_value = 1
    deliver = Mock()
    monkeypatch.setattr(email_codes, "_deliver", deliver)
    await email_codes.send_email_code(redis, "person@example.com")
    email, code = deliver.call_args.args
    assert email == "person@example.com"
    assert len(code) == 6 and code.isdigit()
    assert redis.set.call_args.kwargs == {"nx": True, "ex": settings.email_code_retry_after_seconds}
    assert redis.eval.call_args.args[-2:] == (code, settings.email_code_ttl_seconds)


@pytest.mark.asyncio
async def test_cooldown_does_not_send_again(monkeypatch: pytest.MonkeyPatch) -> None:
    redis = AsyncMock()
    redis.set.return_value = False
    redis.ttl.side_effect = [25, 565]
    deliver = Mock()
    monkeypatch.setattr(email_codes, "_deliver", deliver)
    with pytest.raises(email_codes.EmailCooldown) as error:
        await email_codes.send_email_code(redis, "person@example.com")
    assert error.value.seconds == 25
    assert error.value.expires == 565
    deliver.assert_not_called()
    redis.eval.assert_not_awaited()


@pytest.mark.asyncio
async def test_send_failure_releases_only_its_own_cooldown(monkeypatch: pytest.MonkeyPatch) -> None:
    redis = AsyncMock()
    redis.set.return_value = True
    monkeypatch.setattr(email_codes, "_deliver", Mock(side_effect=OSError()))
    with pytest.raises(email_codes.EmailDeliveryError):
        await email_codes.send_email_code(redis, "person@example.com")
    key, attempt = redis.set.call_args.args
    redis.eval.assert_awaited_once()
    assert redis.eval.call_args.args[1:] == (1, key, attempt)


@pytest.mark.asyncio
@pytest.mark.parametrize("result", ["verified", "code_invalid", "code_expired", "code_attempts_exceeded"])
async def test_verification_uses_one_atomic_redis_command(result: str) -> None:
    redis = AsyncMock()
    redis.eval.return_value = result
    status = await email_codes.verify_email_code(redis, "person@example.com", "012345")
    assert status == result
    redis.eval.assert_awaited_once()
    assert redis.eval.call_args.args[-1] == "012345"
