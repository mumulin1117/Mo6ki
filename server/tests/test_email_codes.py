from __future__ import annotations

from dataclasses import dataclass, field

import pytest

from app.core.config import settings
from app.services import email_codes


@dataclass
class FakeRedis:
    values: dict[str, str] = field(default_factory=dict)
    expirations: dict[str, int] = field(default_factory=dict)
    get_calls: int = 0

    async def set(self, key: str, value: str, *, ex: int) -> None:
        self.values[key] = value
        self.expirations[key] = ex

    async def get(self, key: str) -> str | None:
        self.get_calls += 1
        return self.values.get(key)

    async def delete(self, key: str) -> None:
        self.values.pop(key, None)
        self.expirations.pop(key, None)


@dataclass
class RecordingSender:
    sent: list[tuple[str, str]] = field(default_factory=list)

    async def send(self, email: str, code: str) -> None:
        self.sent.append((email, code))


class FailingSender:
    async def send(self, email: str, code: str) -> None:
        raise RuntimeError("email provider unavailable")


@pytest.mark.asyncio
async def test_send_code_stores_it_in_redis_with_ttl_and_overwrites_previous(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis()
    sender = RecordingSender()
    generated_codes = iter(("123456", "654321"))
    monkeypatch.setattr(email_codes, "generate_email_code", lambda: next(generated_codes))
    monkeypatch.setattr(email_codes, "email_code_sender", sender)

    await email_codes.send_email_code(redis, "person@example.com")  # type: ignore[arg-type]
    await email_codes.send_email_code(redis, "person@example.com")  # type: ignore[arg-type]

    key = "moki:email_code:person@example.com"
    assert redis.values == {key: "654321"}
    assert redis.expirations[key] == settings.email_code_ttl_seconds
    assert sender.sent == [
        ("person@example.com", "123456"),
        ("person@example.com", "654321"),
    ]


@pytest.mark.asyncio
async def test_failed_delivery_removes_code_from_redis(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis()
    monkeypatch.setattr(email_codes, "generate_email_code", lambda: "123456")
    monkeypatch.setattr(email_codes, "email_code_sender", FailingSender())

    with pytest.raises(RuntimeError, match="email provider unavailable"):
        await email_codes.send_email_code(redis, "person@example.com")  # type: ignore[arg-type]

    assert redis.values == {}


@pytest.mark.asyncio
async def test_universal_code_passes_without_a_redis_record(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis()
    monkeypatch.setattr(settings, "email_universal_code", "888888")

    assert await email_codes.verify_email_code(
        redis, "person@example.com", "888888"  # type: ignore[arg-type]
    )
    assert redis.get_calls == 0


@pytest.mark.asyncio
async def test_regular_code_can_be_reused_until_redis_expires_it(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis(
        values={"moki:email_code:person@example.com": "123456"}
    )
    monkeypatch.setattr(settings, "email_universal_code", None)

    assert await email_codes.verify_email_code(
        redis, "person@example.com", "123456"  # type: ignore[arg-type]
    )
    assert await email_codes.verify_email_code(
        redis, "person@example.com", "123456"  # type: ignore[arg-type]
    )
    assert redis.values == {"moki:email_code:person@example.com": "123456"}


@pytest.mark.asyncio
async def test_missing_or_wrong_regular_code_is_rejected(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis()
    monkeypatch.setattr(settings, "email_universal_code", None)

    assert not await email_codes.verify_email_code(
        redis, "person@example.com", "123456"  # type: ignore[arg-type]
    )
    redis.values["moki:email_code:person@example.com"] = "654321"
    assert not await email_codes.verify_email_code(
        redis, "person@example.com", "123456"  # type: ignore[arg-type]
    )
