import secrets
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request, Response, status
from redis.asyncio import Redis
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.core.config import settings
from app.core.redis import get_redis
from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.auth import (
    AppleSessionRequest,
    CompleteRegistrationRequest,
    EmailCodeRequest,
    EmailCodeResponse,
    EmailSessionRequest,
    EmailSessionResponse,
    PendingRegistration,
)
from app.services.auth import (
    AccountUnavailableError,
    AuthenticatedSession,
    IdentityConflict,
    RegistrationExpired,
    VerifiedIdentity,
    can_register_review_email,
    finish_registration,
    identify_account,
)
from app.services.apple_oauth import (
    AppleOAuthRequestError,
    AppleOAuthUnavailableError,
    apple_sign_in_configured,
    exchange_authorization_code,
)
from app.services.email_codes import (
    EmailCooldown, EmailDeliveryError, send_email_code, verify_email_code,
)
from app.services.profiles import InvalidPreferenceCodesError


router = APIRouter()
Database = Annotated[AsyncSession, Depends(get_db)]
Cache = Annotated[Redis, Depends(get_redis)]
LoginResult = EmailSessionResponse | PendingRegistration


async def _login(
    db: AsyncSession, redis: Redis, verified: VerifiedIdentity, name: str | None = None,
) -> LoginResult:
    try:
        return await identify_account(db, redis, verified, name)
    except AccountUnavailableError:
        raise HTTPException(403, detail="account_unavailable") from None
    except (IdentityConflict, IntegrityError):
        raise HTTPException(409, detail="identity_conflict") from None


@router.post("/apple/challenge", summary="创建一次性 Apple 授权请求")
async def apple_challenge(redis: Cache) -> dict[str, str]:
    if not apple_sign_in_configured():
        raise HTTPException(503, detail="apple_unavailable")
    nonce = secrets.token_hex(32)
    await redis.set("moki:apple:nonce:" + nonce, "1", ex=300)
    return {"nonce": nonce}


@router.post("/sessions/apple", response_model=LoginResult, summary="验证 Apple 身份并分流")
async def login_with_apple(payload: AppleSessionRequest, db: Database, redis: Cache) -> LoginResult:
    try:
        grant = await exchange_authorization_code(redis, payload)
    except AppleOAuthUnavailableError:
        raise HTTPException(503, detail="apple_unavailable") from None
    except AppleOAuthRequestError:
        raise HTTPException(401, detail="apple_invalid") from None
    identity = VerifiedIdentity("apple", grant.subject, grant.email, grant.refresh_token)
    return await _login(db, redis, identity, payload.full_name)


@router.post("/email/code", response_model=EmailCodeResponse, summary="发送邮箱验证码")
async def request_email_code(
    request: Request,
    payload: EmailCodeRequest,
    redis: Cache,
    db: Database,
    accept_language: Annotated[str | None, Header()] = None,
) -> EmailCodeResponse:
    try:
        registration_only = await can_register_review_email(db, payload.email)
        await send_email_code(
            redis, payload.email, locale=resolve_locale(accept_language),
            deliver=getattr(request.app.state, "local_delivery", None),
            registration_only=registration_only,
        )
    except EmailCooldown as error:
        raise HTTPException(
            429, detail={
                "code": "code_cooldown", "retryAfterSeconds": error.seconds,
                "expiresInSeconds": error.expires,
            },
            headers={"Retry-After": str(error.seconds)},
        ) from None
    except EmailDeliveryError:
        raise HTTPException(503, detail="email_unavailable") from None
    return EmailCodeResponse(
        retry_after_seconds=settings.email_code_retry_after_seconds,
        expires_in_seconds=settings.email_code_ttl_seconds,
    )


# 新客户端只使用独立的验证路径，防止误连旧服务时在确认规则前建号。
@router.post("/verify/email", response_model=LoginResult, summary="验证邮箱并分流")
async def login_with_email(payload: EmailSessionRequest, redis: Cache, db: Database) -> LoginResult:
    result = await verify_email_code(redis, payload.email, payload.code)
    if result not in {"verified", "review_verified", "registration_verified"}:
        raise HTTPException(401, detail=result)
    identity = VerifiedIdentity(
        "email", payload.email, payload.email, is_review=result == "review_verified",
        registration_only=result == "registration_verified",
    )
    return await _login(db, redis, identity)


@router.post("/sessions/email", deprecated=True, summary="兼容旧版邮箱登录")
async def legacy_email_login(payload: EmailSessionRequest, redis: Cache, db: Database) -> EmailSessionResponse:
    result = await login_with_email(payload, redis, db)
    if isinstance(result, PendingRegistration):
        raise HTTPException(409, detail="Actualiza la aplicación para completar tu registro.")
    return result


@router.post("/registrations/complete", response_model=EmailSessionResponse, summary="确认社区规则并完成注册")
async def complete_registration(
    payload: CompleteRegistrationRequest, db: Database, redis: Cache,
) -> EmailSessionResponse:
    try:
        return await finish_registration(db, redis, payload.registration_token, payload.profile)
    except RegistrationExpired:
        raise HTTPException(401, detail="registration_expired") from None
    except AccountUnavailableError:
        raise HTTPException(403, detail="account_unavailable") from None
    except (IdentityConflict, IntegrityError):
        raise HTTPException(409, detail="identity_conflict") from None
    except InvalidPreferenceCodesError:
        raise HTTPException(422, detail="options_unavailable") from None


@router.delete(
    "/sessions/current",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="退出当前登录会话",
    description="删除当前 Bearer Token 对应的服务端登录会话。",
)
async def logout_current_session(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Database,
) -> Response:
    await db.delete(authenticated.session)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
