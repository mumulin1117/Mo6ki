from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.api.dependencies import get_authenticated_session
from app.models.chat import ConversationMember
from app.models.identity import Profile, user_blocks
from app.services.calls import calls
from app.api.v1.chats import manager
from app.core.asset_urls import gift_image_url
from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.friend import (
    FriendPersonResponse,
    FriendProfileInterestResponse,
    FriendProfileResponse,
    FriendRequestNotice,
    FriendRequestResponse,
    FriendsOverviewResponse,
    UserReportRequest,
)
from app.services.auth import AuthenticatedSession
from app.services.relationships import blocked_between
from app.services.friends import (
    FriendActionError,
    FriendPersonRecord,
    accept_friend_request,
    block_user,
    cancel_friend_request,
    dismiss_friend_request,
    get_friends_overview,
    get_friend_profile,
    list_friend_request_notices,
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
        age=person.age,
        online=manager.is_connected(person.user_id),
        interest_name=person.interest_name,
        interest_icon_url=icon_url,
        relationship=person.relationship,
    )


@router.get("", response_model=FriendsOverviewResponse, summary="获取好友页数据")
async def get_friends(
    request: Request,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> FriendsOverviewResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    overview = await get_friends_overview(db, authenticated.user.id, locale)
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


@router.get("/requests", summary="读取消息页中收到和发出的待处理好友申请")
async def get_friend_request_notices(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[FriendRequestNotice]:
    return await list_friend_request_notices(db, authenticated.user.id)


@router.get(
    "/profiles/{business_id}",
    response_model=FriendProfileResponse,
    summary="获取用户公开详情",
)
async def get_profile_detail(
    request: Request,
    response: Response,
    business_id: int,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> FriendProfileResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    try:
        profile = await get_friend_profile(db, authenticated.user.id, business_id, locale)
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
        shared_dinners=profile.shared_dinners,
        received_gifts=[
            {
                "name": item["name"],
                "quantity": item["quantity"],
                "imageUrl": gift_image_url(item["image_path"], str(request.base_url)),
            }
            for item in profile.received_gifts
        ],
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
        await publish_friend_change(db, business_id)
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
        await publish_friend_change(db, business_id)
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
    await publish_friend_change(db, business_id, end_call_for=authenticated.user.id)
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
    await publish_friend_change(db, business_id)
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
    await publish_friend_change(db, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/blocks", summary="列出当前用户已屏蔽的账号")
async def blocked_people(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[dict]:
    rows = await db.execute(
        select(Profile.business_id, Profile.name, Profile.avatar_url)
        .join(user_blocks, user_blocks.c.blocked_user_id == Profile.user_id)
        .where(user_blocks.c.blocker_user_id == authenticated.user.id)
        .order_by(Profile.name, Profile.business_id)
    )
    return [{"id": row.business_id, "name": row.name, "avatarUrl": row.avatar_url} for row in rows]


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
        await publish_block_change(db, authenticated.user.id, business_id)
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
    await publish_block_change(db, authenticated.user.id, business_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


async def publish_block_change(db: AsyncSession, actor: int, business_id: int) -> None:
    target = await db.scalar(select(Profile.user_id).where(Profile.business_id == business_id))
    if target is None or target == actor:
        return
    event = {"type": "friends.changed"}
    if await db.scalar(select(blocked_between(actor, target))):
        call = calls.active.get(actor)
        if call and target in (call.caller, call.recipient):
            await calls.end(call, "ended")
        # 仅通知双方已有会话不可用，不对外暴露谁执行了哪项操作。
        peer = aliased(ConversationMember)
        conversation_id = await db.scalar(
            select(ConversationMember.conversation_id)
            .join(peer, peer.conversation_id == ConversationMember.conversation_id)
            .where(ConversationMember.user_id == actor, peer.user_id == target)
        )
        if conversation_id is not None:
            event["unavailableConversationId"] = str(conversation_id)
    await manager.send_to_users([actor, target], event)


async def publish_friend_change(
    db: AsyncSession, business_id: int, end_call_for: int | None = None,
) -> None:
    target = await db.scalar(select(Profile.user_id).where(Profile.business_id == business_id))
    if target is None:
        return
    if end_call_for is not None:
        call = calls.active.get(end_call_for)
        if call and target in (call.caller, call.recipient):
            await calls.end(call, "ended")
    # 不推送具体的拉黑、删除或忽略操作，只通知客户端刷新可见关系。
    await manager.send_to_users([target], {"type": "friends.changed"})
