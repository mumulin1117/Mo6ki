from __future__ import annotations

from collections.abc import AsyncIterator
from contextlib import nullcontext
from dataclasses import dataclass, field
from datetime import UTC, date, datetime
from unittest.mock import AsyncMock, MagicMock

import httpx
import pytest
from pydantic import SecretStr

from app.api.dependencies import get_authenticated_session
from app.core.config import settings
from app.schemas.auth import PendingRegistration
from app.core.redis import get_redis
from app.core.security import hash_auth_token
from app.db.session import get_db
from app.main import app
from app.models.identity import AuthIdentity, AuthSession, Profile, User
from app.services import auth as auth_service
from app.services.auth import AuthenticatedSession


@pytest.mark.asyncio
async def test_review_requires_existing_verified_account_and_matching_id(monkeypatch: pytest.MonkeyPatch) -> None:
    user = _user()
    monkeypatch.setattr(settings, "app_review_email", user.email)
    monkeypatch.setattr(settings, "app_review_business_id", user.profile.business_id)
    monkeypatch.setattr(settings, "app_review_code", SecretStr("012345"))
    db = MagicMock()
    db.begin.return_value = nullcontext()
    redis = AsyncMock()
    verified = auth_service.VerifiedIdentity("email", user.email, user.email, is_review=True)
    identity = AuthIdentity(user_id=user.id, provider="email", provider_subject=user.email)
    db.scalar = AsyncMock(side_effect=[None, None, identity, user])
    with pytest.raises(auth_service.AccountUnavailableError):
        await auth_service.identify_account(db, redis, verified)
    with pytest.raises(auth_service.AccountUnavailableError):
        await auth_service.identify_account(db, redis, verified)
    db.add.assert_not_called()
    redis.set.assert_not_awaited()

    user.email_verified_at = datetime.now(UTC)
    user.profile.name = "Demo"
    user.profile.birth_date = date(1992, 1, 2)
    user.profile.meal_price_preference_id = 1
    user.profile.dietary_preference_id = 2
    user.profile.social_preference_id = 3
    db.get = AsyncMock(return_value=object())
    db.flush = AsyncMock()
    db.scalar = AsyncMock(side_effect=[identity, user, None])
    result = await auth_service.identify_account(db, redis, verified)
    assert result.token.startswith(auth_service.REVIEW_TOKEN_PREFIX)
    assert result.user.business_id == user.profile.business_id
    monkeypatch.setattr(settings, "app_review_business_id", user.profile.business_id + 1)
    db.scalar = AsyncMock(side_effect=[identity, user])
    with pytest.raises(auth_service.AccountUnavailableError):
        await auth_service.identify_account(db, redis, verified)
    monkeypatch.setattr(settings, "app_review_business_id", 0)
    db.scalar = AsyncMock(return_value=AuthSession(user=user))
    assert await auth_service.find_authenticated_session(db, result.token) is None


@pytest.mark.asyncio
@pytest.mark.parametrize("provider", ["email", "apple"])
async def test_verification_does_not_create_an_account(provider: str) -> None:
    db = MagicMock()
    db.begin.return_value = nullcontext()
    db.scalar = AsyncMock(return_value=None)
    redis = AsyncMock()
    email = "person@example.com"
    subject = email if provider == "email" else "apple-user"
    verified = auth_service.VerifiedIdentity(provider, subject, email)
    result = await auth_service.identify_account(db, redis, verified)
    assert isinstance(result, PendingRegistration)
    assert result.registration_token
    assert result.expires_in_seconds == auth_service.REGISTRATION_SECONDS
    redis.set.assert_awaited_once()
    db.add.assert_not_called()
    db.flush.assert_not_called()


@pytest.mark.asyncio
async def test_repeat_login_reuses_account_and_replaces_old_token() -> None:
    user = _user()
    user.profile.name = "Alex"
    user.profile.birth_date = date(1992, 1, 2)
    user.profile.meal_price_preference_id = 1
    user.profile.dietary_preference_id = 2
    user.profile.social_preference_id = 3
    identity = AuthIdentity(user_id=user.id, provider="email", provider_subject=user.email)
    session = AuthSession(user_id=user.id, token_hash=hash_auth_token("moki_old"))
    db = MagicMock()
    db.begin.return_value = nullcontext()
    db.scalar = AsyncMock(side_effect=[identity, user, session])
    db.get = AsyncMock(return_value=object())
    db.flush = AsyncMock()
    redis = AsyncMock()
    verified = auth_service.VerifiedIdentity("email", user.email, user.email)
    result = await auth_service.identify_account(db, redis, verified)
    assert result.user.profile_completed
    assert session.token_hash == hash_auth_token(result.token)
    db.add.assert_not_called()
    redis.set.assert_not_called()


@dataclass
class FakeEndpointDb:
    deleted: list[object] = field(default_factory=list)
    commits: int = 0

    async def delete(self, value: object) -> None:
        self.deleted.append(value)

    async def commit(self) -> None:
        self.commits += 1


@pytest.fixture
async def client() -> AsyncIterator[httpx.AsyncClient]:
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.mark.asyncio
@pytest.mark.parametrize("reason", ["code_expired", "code_invalid", "code_attempts_exceeded"])
async def test_rejected_code_never_creates_a_session(client: httpx.AsyncClient, reason: str) -> None:
    redis = AsyncMock()
    redis.eval.return_value = reason
    db = MagicMock()
    app.dependency_overrides[get_redis] = lambda: redis
    app.dependency_overrides[get_db] = lambda: db
    response = await client.post(
        "/api/v1/auth/verify/email", json={"email": "person@example.com", "code": "123456"}
    )
    assert response.status_code == 401
    assert response.json()["detail"] == reason
    db.begin.assert_not_called()


@pytest.mark.asyncio
@pytest.mark.parametrize("accepted", [False, "true", 1, None])
async def test_registration_requires_explicit_consent(client: httpx.AsyncClient, accepted: object) -> None:
    redis = AsyncMock()
    app.dependency_overrides[get_redis] = lambda: redis
    app.dependency_overrides[get_db] = lambda: MagicMock()
    profile = {
        "name": "Alex", "birth_date": "1992-01-02", "meal_price_code": "standard",
        "dietary_code": "any", "language_codes": ["es"], "social_code": "quiet",
        "food_restriction_codes": ["none"], "rulesVersion": "2026-12-16", "rulesAccepted": accepted,
    }
    response = await client.post(
        "/api/v1/auth/registrations/complete",
        json={"registrationToken": "a" * 64, "profile": profile},
    )
    assert response.status_code == 422
    assert any(error["loc"][-1] == "rulesAccepted" for error in response.json()["detail"])
    redis.get.assert_not_awaited()


@pytest.mark.asyncio
async def test_get_me_requires_authentication(client: httpx.AsyncClient) -> None:
    response = await client.get("/api/v1/me")

    assert response.status_code == 401
    assert response.headers["www-authenticate"] == "Bearer"


@pytest.mark.asyncio
async def test_get_me_returns_public_profile_without_internal_user_id(
    client: httpx.AsyncClient,
) -> None:
    authenticated = _authenticated_session()
    app.dependency_overrides[get_authenticated_session] = lambda: authenticated

    response = await client.get(
        "/api/v1/me", headers={"Authorization": "Bearer moki_token"}
    )

    assert response.status_code == 200
    assert response.json()["businessId"] == 60000
    assert "id" not in response.json()
    assert "userId" not in response.json()


@pytest.mark.asyncio
async def test_logout_deletes_server_session(
    client: httpx.AsyncClient,
) -> None:
    authenticated = _authenticated_session()
    db = FakeEndpointDb()

    async def override_db() -> AsyncIterator[FakeEndpointDb]:
        yield db

    app.dependency_overrides[get_authenticated_session] = lambda: authenticated
    app.dependency_overrides[get_db] = override_db

    response = await client.delete(
        "/api/v1/auth/sessions/current",
        headers={"Authorization": "Bearer moki_token"},
    )

    assert response.status_code == 204
    assert db.deleted == [authenticated.session]
    assert db.commits == 1


@pytest.mark.asyncio
async def test_refresh_endpoint_does_not_exist(client: httpx.AsyncClient) -> None:
    response = await client.post("/api/v1/auth/sessions/refresh")

    assert response.status_code == 404


def _user() -> User:
    user = User(
        id=41,
        email="person@example.com",
        status="active",
    )
    profile = Profile(
        user_id=41,
        business_id=60000,
        name=None,
        bio=None,
        avatar_url=None,
        city_code=None,
    )
    user.profile = profile
    return user


def _authenticated_session() -> AuthenticatedSession:
    session = AuthSession(
        id="a9fb012a-a87f-4706-b69f-f3e0bf4e0fd2",
        user_id=41,
        token_hash=hash_auth_token("moki_token"),
    )
    return AuthenticatedSession(session=session, user=_user())
