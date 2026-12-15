from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Response, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.core.config import settings
from app.core.redis import get_redis
from app.db.session import get_db
from app.schemas.auth import (
    AppleSessionRequest,
    EmailCodeRequest,
    EmailCodeResponse,
    EmailSessionRequest,
    EmailSessionResponse,
)
from app.services.auth import (
    AccountUnavailableError,
    AuthenticatedSession,
    create_apple_session,
    create_email_session,
    serialize_current_user,
)
from app.services.apple_oauth import (
    AppleOAuthRequestError,
    AppleOAuthUnavailableError,
    exchange_authorization_code,
)
from app.services.email_codes import send_email_code, verify_email_code


router = APIRouter()


@router.post(
    "/sessions/apple",
    response_model=EmailSessionResponse,
    summary="使用 Apple 登录",
    description=(
        "接收客户端从 Apple identity token 解析出的身份信息；首次登录时创建账号，"
        "同邮箱账号存在时合并 Apple 身份。"
    ),
)
async def login_with_apple(
    payload: AppleSessionRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> EmailSessionResponse:
    try:
        encrypted_refresh_token = await exchange_authorization_code(
            payload.authorization_code
        )
        token, user = await create_apple_session(
            db,
            payload.apple_subject,
            payload.email,
            payload.full_name,
            encrypted_refresh_token,
        )
    except AppleOAuthUnavailableError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Apple sign-in is not configured",
        ) from None
    except AppleOAuthRequestError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Apple authorization could not be validated",
        ) from None
    except AccountUnavailableError:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Account is not available",
        ) from None
    return EmailSessionResponse(token=token, user=serialize_current_user(user))


@router.post(
    "/email/code",
    response_model=EmailCodeResponse,
    summary="发送邮箱验证码",
    description="向规范化后的邮箱地址发送一次性登录验证码。",
)
async def request_email_code(
    payload: EmailCodeRequest,
    redis: Annotated[Redis, Depends(get_redis)],
) -> EmailCodeResponse:
    await send_email_code(redis, payload.email)
    return EmailCodeResponse(
        retry_after_seconds=settings.email_code_retry_after_seconds
    )


@router.post(
    "/sessions/email",
    response_model=EmailSessionResponse,
    summary="使用邮箱验证码登录",
    description="校验邮箱验证码并创建登录会话；首次登录时会同时创建用户资料。",
)
async def login_with_email(
    payload: EmailSessionRequest,
    redis: Annotated[Redis, Depends(get_redis)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> EmailSessionResponse:
    if not await verify_email_code(redis, payload.email, payload.code):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired verification code",
        )

    try:
        token, user = await create_email_session(db, payload.email)
    except AccountUnavailableError:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Account is not available",
        ) from None
    return EmailSessionResponse(token=token, user=serialize_current_user(user))


@router.delete(
    "/sessions/current",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="退出当前登录会话",
    description="删除当前 Bearer Token 对应的服务端登录会话。",
)
async def logout_current_session(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    await db.delete(authenticated.session)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
    create_apple_session,
