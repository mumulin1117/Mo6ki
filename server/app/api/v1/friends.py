from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.db.session import get_db
from app.schemas.friend import (
    FriendPersonResponse,
    FriendProfileInterestResponse,
    FriendProfileResponse,
    FriendRequestResponse,
    FriendsOverviewResponse,
    UserReportRequest,
)
from app.services.auth import AuthenticatedSession
from app.services.friends import (
    FriendActionError,
    FriendPersonRecord,
    accept_friend_request,
    block_user,
    cancel_friend_request,
    dismiss_friend_request,
    get_friends_overview,
    get_friend_profile,
    remove_friend,
    report_user,
    send_friend_request,
    unblock_user,
)
router = APIRouter()


def _person_response(request: Request, person: FriendPersonRecord) -> FriendPersonResponse:
    icon_url = (
        str(request.url_for("interest_assets", path=person.interest_icon_path))
        if person.interest_icon_path is not None
        else None
    )
    return FriendPersonResponse(
        business_id=person.business_id,
        name=person.name,
        avatar_url=person.avatar_url,
        interest_name=person.interest_name,
        interest_icon_url=icon_url,
        relationship=person.relationship,
    )


@router.get("", response_model=FriendsOverviewResponse, summary="获取好友页数据")
async def get_friends(
    request: Request,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> FriendsOverviewResponse:
    overview = await get_friends_overview(db, authenticated.user.id)
    return FriendsOverviewResponse(
        friends=[_person_response(request, person) for person in overview.friends],
        recent_tablemates=[
            _person_response(request, person) for person in overview.recent_tablemates
        ],
        incoming_requests=[
            FriendRequestResponse(requester=_person_response(request, person))
            for person in overview.incoming_requests
        ],
    )


@router.get(
    "/profiles/{business_id}",
    response_model=FriendProfileResponse,
    summary="获取用户公开详情",
)
async def get_profile_detail(
    request: Request,
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> FriendProfileResponse:
    try:
        profile = await get_friend_profile(db, authenticated.user.id, business_id)
    except FriendActionError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=error.code) from None
    return FriendProfileResponse(
        business_id=profile.business_id,
        name=profile.name,
        avatar_url=profile.avatar_url,
        age=profile.age,
        city_name=profile.city_name,
        bio=profile.bio,
        relationship=profile.relationship,
        dinners_together=profile.dinners_together,
        interests=[
            FriendProfileInterestResponse(
                name=interest.name,
                icon_url=(
                    str(request.url_for("interest_assets", path=interest.icon_path))
                    if interest.icon_path is not None
                    else None
                ),
            )
            for interest in profile.interests
        ],
    )


@router.post(
    "/requests/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="发送好友请求",
)
async def post_friend_request(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await send_friend_request(db, authenticated.user.id, business_id)
    except FriendActionError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=error.code) from None
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/requests/{business_id}/accept",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="接受好友请求",
)
async def post_accept_friend_request(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await accept_friend_request(db, authenticated.user.id, business_id)
    except FriendActionError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=error.code) from None
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete(
    "/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="移除好友",
)
async def delete_friend(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    await remove_friend(db, authenticated.user.id, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/reports/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="举报用户",
)
async def post_user_report(
    business_id: int,
    payload: UserReportRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await report_user(
            db,
            authenticated.user.id,
            business_id,
            payload.category,
            payload.details,
        )
    except FriendActionError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=error.code) from None
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete(
    "/requests/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="暂不接受好友请求",
)
async def delete_friend_request(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    await dismiss_friend_request(db, authenticated.user.id, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete(
    "/requests/{business_id}/cancel",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="撤回已发送的好友请求",
)
async def delete_outgoing_friend_request(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    await cancel_friend_request(db, authenticated.user.id, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/blocks/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="将用户加入黑名单",
)
async def post_user_block(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await block_user(db, authenticated.user.id, business_id)
    except FriendActionError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=error.code) from None
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete(
    "/blocks/{business_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="将用户移出黑名单",
)
async def delete_user_block(
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    await unblock_user(db, authenticated.user.id, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
