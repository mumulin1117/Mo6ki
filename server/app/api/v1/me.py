from typing import Annotated

from fastapi import (
    APIRouter,
    Depends,
    File,
    Header,
    HTTPException,
    Request,
    Response,
    UploadFile,
    status,
)
from sqlalchemy import case, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.core.config import settings
from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.auth import CurrentUserInterestResponse, CurrentUserResponse
from app.schemas.plan import MyPlanResponse
from app.schemas.profile import (
    CurrentProfilePreferencesResponse,
    DinnerPrivacyRequest,
    NotificationPreference,
    ProfileEditRequest,
    ProfilePreferencesUpdateRequest,
    ConfirmedProfileRequest,
)
from app.services.auth import AuthenticatedSession, delete_account, serialize_current_user
from app.api.v1.chats import manager
from app.models.identity import AuthIdentity, user_friendships
from app.services.apple_oauth import (
    AppleOAuthRequestError,
    AppleOAuthUnavailableError,
    revoke_refresh_token,
)
from app.services.avatar_storage import (
    AvatarStorageUnavailableError,
    InvalidAvatarImageError,
    avatar_extension,
    delete_avatar,
    owned_avatar_object_key,
    upload_avatar,
)
from app.services.profiles import (
    InvalidPreferenceCodesError,
    complete_profile_setup,
    get_current_profile_preferences,
    get_current_user_profile,
    update_current_profile_preferences,
    update_current_user_avatar,
    update_current_user_profile,
)
from app.services.plans import list_my_plans
from app.services.relationships import blocked_between


router = APIRouter()


@router.delete(
    "",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="删除当前账号",
    description=(
        "撤销认证身份和会话，清除个人资料及业务关联，并匿名化必须保留的历史记录。"
    ),
)
async def delete_current_account(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    apple_identity = await db.scalar(
        select(AuthIdentity).where(
            AuthIdentity.user_id == authenticated.user.id,
            AuthIdentity.provider == "apple",
        )
    )
    if apple_identity is not None:
        if apple_identity.apple_refresh_token is None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Sign in with Apple again before deleting this account",
            )
        try:
            await revoke_refresh_token(apple_identity.apple_refresh_token)
        except AppleOAuthUnavailableError:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Apple token revocation is not configured",
            ) from None
        except AppleOAuthRequestError:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Apple authorization could not be revoked",
            ) from None
    profile = authenticated.user.profile
    object_key = owned_avatar_object_key(
        profile.avatar_url if profile is not None else None,
        settings.oss_avatar_prefix,
        authenticated.user.id,
    )
    if object_key is not None:
        try:
            await delete_avatar(
                endpoint=settings.oss_endpoint,
                bucket_name=settings.oss_bucket_name,
                access_key_id=settings.oss_access_key_id,
                access_key_secret=settings.oss_access_key_secret,
                object_key=object_key,
            )
        except AvatarStorageUnavailableError:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Avatar storage is not configured",
            ) from None
    await delete_account(db, authenticated.user)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get(
    "/profile/preferences",
    response_model=CurrentProfilePreferencesResponse,
    summary="获取当前用户的用餐偏好",
)
async def get_profile_preferences(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CurrentProfilePreferencesResponse:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile is unavailable",
        )
    try:
        preferences = await get_current_profile_preferences(db, profile)
    except RuntimeError:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile preferences are incomplete",
        ) from None
    return CurrentProfilePreferencesResponse(
        meal_price_code=preferences.meal_price_code,
        dietary_code=preferences.dietary_code,
        food_restriction_codes=preferences.food_restriction_codes,
        food_restriction_notes=preferences.food_restriction_notes,
        language_codes=preferences.language_codes,
        interest_codes=preferences.interest_codes,
        social_code=preferences.social_code,
    )


@router.patch("/profile/dinner-notifications", status_code=204, summary="更新应用内饭局提醒")
async def set_dinner_notifications(
    payload: NotificationPreference,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(409, detail="PROFILE_NOT_FOUND")
    profile.dinner_notifications = payload.enabled
    await db.commit()
    return Response(status_code=204)


@router.patch(
    "/profile/dinner-privacy",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="设置好友资料页共同饭局明细的可见性",
)
async def update_dinner_privacy(
    payload: DinnerPrivacyRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="User profile is unavailable")
    profile.private_dinner_history = payload.private_dinner_history
    await db.commit()
    user_id = authenticated.user.id
    friendships = user_friendships.c
    peers = await db.scalars(
        select(case(
            (friendships.user_id == user_id, friendships.friend_user_id),
            else_=friendships.user_id,
        )).where(
            or_(friendships.user_id == user_id, friendships.friend_user_id == user_id),
            ~blocked_between(friendships.user_id, friendships.friend_user_id),
        )
    )
    await manager.send_to_users(list(peers), {
        "type": "profile.changed", "businessId": profile.business_id,
    })
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.patch(
    "/profile/preferences",
    response_model=CurrentProfilePreferencesResponse,
    summary="更新当前用户的用餐偏好",
)
async def patch_profile_preferences(
    payload: ProfilePreferencesUpdateRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CurrentProfilePreferencesResponse:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile is unavailable",
        )
    try:
        await update_current_profile_preferences(
            db=db,
            profile=profile,
            meal_price_code=payload.meal_price_code,
            dietary_code=payload.dietary_code,
            food_restriction_codes=payload.food_restriction_codes,
            food_restriction_notes=payload.food_restriction_notes,
            language_codes=payload.language_codes,
            interest_codes=payload.interest_codes,
            social_code=payload.social_code,
        )
    except InvalidPreferenceCodesError:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="One or more profile options are unavailable",
        ) from None
    updated = await get_current_profile_preferences(db, profile)
    return CurrentProfilePreferencesResponse(
        meal_price_code=updated.meal_price_code,
        dietary_code=updated.dietary_code,
        food_restriction_codes=updated.food_restriction_codes,
        food_restriction_notes=updated.food_restriction_notes,
        language_codes=updated.language_codes,
        interest_codes=updated.interest_codes,
        social_code=updated.social_code,
    )


@router.get(
    "",
    response_model=CurrentUserResponse,
    summary="获取当前用户信息",
    description="根据 Bearer Token 返回当前已登录用户及其资料信息。",
)
async def get_me(
    request: Request,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> CurrentUserResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await _current_user_response(
        request=request,
        authenticated=authenticated,
        db=db,
        locale=locale,
    )


async def _current_user_response(
    request: Request,
    authenticated: AuthenticatedSession,
    db: AsyncSession,
    locale: str,
) -> CurrentUserResponse:
    details = await get_current_user_profile(
        db=db,
        user_id=authenticated.user.id,
        locale=locale,
    )
    return serialize_current_user(authenticated.user).model_copy(
        update={
            "city_name": details.city_name,
            "balance_coins": details.balance_coins,
            "interests": [
                CurrentUserInterestResponse(
                    code=interest.code,
                    name=interest.name,
                    icon_url=(
                        str(
                            request.url_for(
                                "interest_assets",
                                path=interest.icon_path,
                            )
                        )
                        if interest.icon_path is not None
                        else None
                    ),
                )
                for interest in details.interests
            ],
        }
    )


@router.patch(
    "/profile",
    response_model=CurrentUserResponse,
    summary="编辑当前用户资料",
    description="更新当前用户的展示名称、简介和兴趣标签。",
)
async def patch_profile(
    payload: ProfileEditRequest,
    request: Request,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> CurrentUserResponse:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile is unavailable",
        )
    try:
        await update_current_user_profile(
            db=db,
            profile=profile,
            name=payload.name,
            bio=payload.bio,
            interest_codes=payload.interest_codes,
        )
    except InvalidPreferenceCodesError:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="One or more interests are unavailable",
        ) from None

    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await _current_user_response(
        request=request,
        authenticated=authenticated,
        db=db,
        locale=locale,
    )


@router.put(
    "/profile/avatar",
    response_model=CurrentUserResponse,
    summary="更新当前用户头像",
    description="上传 JPEG、PNG 或 WebP 头像，文件大小不得超过 5 MB。",
)
async def put_profile_avatar(
    request: Request,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    file: Annotated[UploadFile, File(description="头像图片文件。")],
    accept_language: Annotated[str | None, Header()] = None,
) -> CurrentUserResponse:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile is unavailable",
        )

    data = await file.read(settings.avatar_max_bytes + 1)
    await file.close()
    if not data or len(data) > settings.avatar_max_bytes:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="Avatar must be no larger than 5 MB",
        )
    try:
        extension = avatar_extension(data)
    except InvalidAvatarImageError:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Avatar must be a JPEG, PNG, or WebP image",
        ) from None

    try:
        stored_avatar = await upload_avatar(
            endpoint=settings.oss_endpoint,
            bucket_name=settings.oss_bucket_name,
            access_key_id=settings.oss_access_key_id,
            access_key_secret=settings.oss_access_key_secret,
            avatar_prefix=settings.oss_avatar_prefix,
            public_base_url=settings.oss_public_base_url,
            user_id=profile.user_id,
            extension=extension,
            data=data,
        )
    except AvatarStorageUnavailableError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Avatar storage is not configured",
        ) from None
    try:
        await update_current_user_avatar(
            db=db,
            profile=profile,
            avatar_url=stored_avatar.public_url,
        )
    except Exception:
        await delete_avatar(
            endpoint=settings.oss_endpoint,
            bucket_name=settings.oss_bucket_name,
            access_key_id=settings.oss_access_key_id,
            access_key_secret=settings.oss_access_key_secret,
            object_key=stored_avatar.object_key,
        )
        raise
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await _current_user_response(
        request=request,
        authenticated=authenticated,
        db=db,
        locale=locale,
    )


@router.get(
    "/plans",
    response_model=list[MyPlanResponse],
    summary="获取我的计划",
    description="按当前用户的 Host、成员或待处理邀请关系返回计划列表。",
)
async def get_my_plans(
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> list[MyPlanResponse]:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await list_my_plans(
        db=db,
        current_user_id=authenticated.user.id,
        locale=locale,
    )


@router.put(
    "/profile",
    response_model=CurrentUserResponse,
    summary="完成用户资料",
    description="一次性保存资料完善流程的基础资料与用餐偏好。",
)
async def put_profile(
    payload: ConfirmedProfileRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CurrentUserResponse:
    profile = authenticated.user.profile
    if profile is None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User profile is unavailable",
        )
    try:
        await complete_profile_setup(db, profile, payload)
        await db.commit()
    except InvalidPreferenceCodesError:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="One or more profile options are unavailable",
        ) from None
    return serialize_current_user(authenticated.user)
