from __future__ import annotations

from collections.abc import AsyncIterator
from contextlib import AbstractAsyncContextManager
from dataclasses import dataclass, field
from typing import Any

import httpx
import pytest

from app.api.dependencies import get_authenticated_session
from app.core.config import settings
from app.core.redis import get_redis
from app.core.security import hash_auth_token
from app.db.session import get_db
from app.main import app
from app.models.identity import AuthIdentity, AuthSession, Profile, User
from app.services import auth as auth_service
from app.services.auth import AuthenticatedSession


class BeginContext(AbstractAsyncContextManager[None]):
    async def __aenter__(self) -> None:
        return None

    async def __aexit__(self, *args: object) -> None:
        return None


@dataclass
class FakeAuthDb:
    scalar_results: list[Any]
    added: list[Any] = field(default_factory=list)
    next_user_id: int = 41
    next_business_id: int = 60000

    def begin(self) -> BeginContext:
        return BeginContext()

    async def scalar(self, _statement: object) -> Any:
        return self.scalar_results.pop(0)

    def add(self, value: Any) -> None:
        self.added.append(value)

    def add_all(self, values: tuple[Any, ...]) -> None:
        self.added.extend(values)

    async def flush(self) -> None:
        for value in self.added:
            if isinstance(value, User) and value.id is None:
                value.id = self.next_user_id
            if isinstance(value, Profile):
                if value.user_id is None:
                    value.user_id = self.next_user_id
                if value.business_id is None:
                    value.business_id = self.next_business_id


@pytest.mark.asyncio
async def test_first_email_login_creates_user_identity_profile_and_session(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    db = FakeAuthDb([None, None])
    monkeypatch.setattr(auth_service, "generate_auth_token", lambda: "moki_first")

    token, user = await auth_service.create_email_session(  # type: ignore[arg-type]
        db, "person@example.com"
    )

    assert token == "moki_first"
    assert user.email == "person@example.com"
    assert user.profile is not None
    assert user.profile.user_id == user.id
    identities = [value for value in db.added if isinstance(value, AuthIdentity)]
    sessions = [value for value in db.added if isinstance(value, AuthSession)]
    assert len(identities) == 1
    assert identities[0].provider_subject == "person@example.com"
    assert len(sessions) == 1
    assert sessions[0].user_id == user.id
    assert sessions[0].token_hash == hash_auth_token(token)


@pytest.mark.asyncio
async def test_repeat_login_reuses_account_and_replaces_old_token(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    user = _user()
    identity = AuthIdentity(
        id=5,
        user_id=user.id,
        provider="email",
        provider_subject=user.email,
        verified_at=user.email_verified_at,
    )
    identity.user = user
    existing_session = AuthSession(
        id="a9fb012a-a87f-4706-b69f-f3e0bf4e0fd2",
        user_id=user.id,
        token_hash=hash_auth_token("moki_old"),
    )
    db = FakeAuthDb([identity, existing_session])
    monkeypatch.setattr(auth_service, "generate_auth_token", lambda: "moki_new")

    token, returned_user = await auth_service.create_email_session(  # type: ignore[arg-type]
        db, "person@example.com"
    )

    assert token == "moki_new"
    assert returned_user is user
    assert existing_session.token_hash == hash_auth_token("moki_new")
    assert not any(isinstance(value, User) for value in db.added)
    assert not any(isinstance(value, AuthSession) for value in db.added)


@dataclass
class FakeRedis:
    values: dict[str, str] = field(default_factory=dict)
    get_calls: int = 0

    async def get(self, key: str) -> str | None:
        self.get_calls += 1
        return self.values.get(key)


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
async def test_universal_code_login_does_not_require_redis_entry(
    client: httpx.AsyncClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    redis = FakeRedis()
    endpoint_db = FakeEndpointDb()

    async def override_redis() -> AsyncIterator[FakeRedis]:
        yield redis

    async def override_db() -> AsyncIterator[FakeEndpointDb]:
        yield endpoint_db

    async def fake_create_session(_db: object, email: str) -> tuple[str, User]:
        assert email == "person@example.com"
        return "moki_returned", _user()

    app.dependency_overrides[get_redis] = override_redis
    app.dependency_overrides[get_db] = override_db
    monkeypatch.setattr(settings, "email_universal_code", "888888")
    monkeypatch.setattr(
        "app.api.v1.auth.create_email_session", fake_create_session
    )

    response = await client.post(
        "/api/v1/auth/sessions/email",
        json={"email": " Person@Example.COM ", "code": "888888"},
    )

    assert response.status_code == 200
    assert response.json() == {
        "token": "moki_returned",
        "user": {
            "businessId": 60000,
            "email": "person@example.com",
            "status": "active",
            "name": None,
            "bio": None,
            "avatarUrl": None,
            "cityCode": None,
            "profileCompleted": False,
        },
    }
    assert redis.get_calls == 0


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
