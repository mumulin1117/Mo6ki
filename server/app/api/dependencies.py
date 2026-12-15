from dataclasses import dataclass
from hmac import compare_digest
from typing import Annotated

from fastapi import Depends, Header, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.services.auth import AuthenticatedSession, find_authenticated_session
from app.core.config import settings


bearer_scheme = HTTPBearer(auto_error=False)


@dataclass(frozen=True, slots=True)
class ModerationAdmin:
    actor: str


async def get_moderation_admin(
    api_key: Annotated[str | None, Header(alias="X-Admin-Key")] = None,
    actor: Annotated[str | None, Header(alias="X-Admin-Actor")] = None,
) -> ModerationAdmin:
    expected_key = settings.moderation_admin_api_key
    if expected_key is None or api_key is None or not compare_digest(api_key, expected_key):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Valid moderation administrator credentials are required",
        )
    normalized_actor = (actor or "moderation-admin").strip()
    if not normalized_actor or len(normalized_actor) > 100:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Invalid moderation actor",
        )
    return ModerationAdmin(actor=normalized_actor)


async def get_authenticated_session(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(bearer_scheme)
    ],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> AuthenticatedSession:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )

    authenticated = await find_authenticated_session(db, credentials.credentials)
    if authenticated is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication token",
            headers={"WWW-Authenticate": "Bearer"},
        )
    request.state.authenticated_user_id = authenticated.user.id
    request.state.authenticated_user_email = authenticated.user.email
    request.state.authenticated_user_nickname = (
        authenticated.user.profile.name
        if authenticated.user.profile is not None
        else None
    )
    if authenticated.user.status not in {"active", "restricted"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Account is not available",
        )
    return authenticated
