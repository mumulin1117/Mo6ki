from base64 import b64decode
from datetime import UTC, datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.v1.chats import manager
from app.models.plans import Plan, PlanMembership

from app.api.dependencies import get_authenticated_session
from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.plan import (
    CreatePlanRequest,
    PlanEditRequest,
    AdditionalInvitations,
    DinnerFeedback,
    CreatePlanReportRequest,
    CreatePlanReportResponse,
    CreatePlanResponse,
    DiscoverPlanResponse,
    PlanDetailResponse,
    PlanInviteeResponse,
    SentInvitationDetailResponse,
)
from app.services.auth import AuthenticatedSession
from app.services.plans import (
    PlanActionError,
    PlanReportError,
    cancel_plan_membership,
    edit_plan,
    invite_more,
    cancel_dinner,
    save_feedback,
    check_in_to_plan,
    create_plan,
    create_plan_report,
    confirm_plan_attendance,
    finish_plan,
    get_plan_cover,
    get_plan_detail,
    join_plan,
    list_discover_plans,
    list_plan_invitees,
    get_sent_invitation_detail,
    mark_restaurant_booked,
)


router = APIRouter()


def decode_cover(value: str | None) -> bytes | None:
    if value is None:
        return None
    try:
        cover = b64decode(value, validate=True)
    except ValueError:
        raise HTTPException(422, detail="INVALID_COVER") from None
    if not cover.startswith(b"\xff\xd8\xff") or not cover.endswith(b"\xff\xd9"):
        raise HTTPException(422, detail="INVALID_COVER")
    return cover


async def publish_plan_change(db: AsyncSession, plan_id: UUID, actor: int, action: str) -> None:
    # 事务提交后仅向关联方传递失效通知，客户端重新按当前权限拉取详情。
    recipients = await db.scalars(
        select(PlanMembership.user_id).join(Plan, Plan.id == PlanMembership.plan_id)
        .where(Plan.public_id == plan_id, PlanMembership.user_id != actor,
               PlanMembership.status.in_(("active", "pending", "rejected")))
    )
    await manager.send_to_users(list(recipients), {
        "type": "plan.changed", "planId": str(plan_id), "action": action,
    })


@router.patch("/{plan_id}", status_code=204)
async def patch_plan(
    plan_id: UUID,
    payload: PlanEditRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> Response:
    try:
        await edit_plan(
            db, authenticated.user.id, plan_id, payload, decode_cover(payload.cover_jpeg_base64),
            locale=resolve_locale(accept_language),
        )
    except PlanActionError as error:
        _raise_plan_action_error(error)
    await publish_plan_change(db, plan_id, authenticated.user.id, "edited")
    return Response(status_code=204)


@router.post("/{plan_id}/invitations", status_code=204)
async def post_invites(
    plan_id: UUID,
    payload: AdditionalInvitations,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        invited = await invite_more(db, authenticated.user.id, plan_id, payload.invited_business_ids)
    except PlanActionError as error:
        _raise_plan_action_error(error)
    await manager.send_to_users(list(invited), {
        "type": "plan.changed", "planId": str(plan_id), "action": "invited",
    })
    return Response(status_code=204)


@router.post("/{plan_id}/cancel", status_code=204)
async def cancel_hosted_plan(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await cancel_dinner(db, authenticated.user.id, plan_id)
    except PlanActionError as error:
        _raise_plan_action_error(error)
    await publish_plan_change(db, plan_id, authenticated.user.id, "cancelled")
    return Response(status_code=204)


@router.put("/{plan_id}/feedback", status_code=204)
async def put_feedback(
    plan_id: UUID,
    payload: DinnerFeedback,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await save_feedback(db, authenticated.user.id, plan_id, payload)
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=204)


@router.get("/{plan_id}/cover", summary="读取可见的饭局封面")
async def read_plan_cover(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    image = await get_plan_cover(db, plan_id, authenticated.user.id)
    if image is None:
        raise HTTPException(404, detail="COVER_NOT_FOUND")
    return Response(image, media_type="image/jpeg", headers={
        "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff",
    })


@router.post(
    "/{plan_id}/reports",
    response_model=CreatePlanReportResponse,
    status_code=status.HTTP_201_CREATED,
    summary="提交餐局举报",
    description="将当前用户对餐局的举报写入服务端审核队列。",
)
async def post_plan_report(
    plan_id: UUID,
    payload: CreatePlanReportRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CreatePlanReportResponse:
    try:
        report_id, report_status = await create_plan_report(
            db=db,
            current_user_id=authenticated.user.id,
            plan_public_id=plan_id,
            category=payload.category,
            details=payload.details,
        )
    except PlanReportError as error:
        status_code = (
            status.HTTP_404_NOT_FOUND
            if error.code == "PLAN_NOT_FOUND"
            else status.HTTP_409_CONFLICT
        )
        raise HTTPException(status_code=status_code, detail=error.code) from None
    return CreatePlanReportResponse(id=report_id, status=report_status)


@router.get(
    "/invitees",
    response_model=list[PlanInviteeResponse],
    summary="获取可邀请用户",
)
async def get_plan_invitees(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[PlanInviteeResponse]:
    return await list_plan_invitees(db, authenticated.user.id)


@router.post(
    "",
    response_model=CreatePlanResponse,
    status_code=status.HTTP_201_CREATED,
    summary="创建聚餐计划并发送邀请",
)
async def post_plan(
    payload: CreatePlanRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> CreatePlanResponse:
    if payload.starts_at <= datetime.now(UTC):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="startsAt must be in the future",
        )
    price_min = Decimal(payload.price_min)
    price_max = Decimal(payload.price_max)
    if price_min > price_max:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="priceMin must not exceed priceMax",
        )
    try:
        created = await create_plan(
            cover_jpeg=decode_cover(payload.cover_jpeg_base64),
            address=payload.address,
            db=db,
            current_user_id=authenticated.user.id,
            title=payload.title,
            access_mode=payload.access_mode,
            capacity=payload.capacity,
            invited_business_ids=payload.invited_business_ids,
            starts_at=payload.starts_at,
            city_code=payload.city_code,
            city_name=payload.city_name,
            area_name=payload.area_name,
            venue_name=payload.venue_name,
            price_min=price_min,
            price_max=price_max,
            currency_code=payload.currency_code,
            locale=resolve_locale(accept_language),
        )
        await publish_plan_change(db, created.id, authenticated.user.id, "invited")
        return created
    except PlanActionError as error:
        if error.code in {
            "INVITEE_NOT_FOUND",
            "INVITEE_NOT_FRIEND",
            "CAPACITY_TOO_SMALL",
            "LOCATION_NOT_FOUND",
        }:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=error.code,
            ) from None
        _raise_plan_action_error(error)


@router.get(
    "",
    response_model=list[DiscoverPlanResponse],
    summary="获取发现计划",
    description="返回当前用户尚未关联的开放计划列表。",
)
async def get_plans(
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    city_code: Annotated[str | None, Query(alias="cityCode")] = None,
    area_names: Annotated[list[str] | None, Query(alias="areaName")] = None,
    starts_at_from: Annotated[datetime | None, Query(alias="startsAtFrom")] = None,
    starts_at_before: Annotated[datetime | None, Query(alias="startsAtBefore")] = None,
    weekdays: Annotated[list[int] | None, Query(alias="weekday")] = None,
    start_hour_from: Annotated[
        int | None,
        Query(alias="startHourFrom", ge=0, le=23),
    ] = None,
    start_hour_before: Annotated[
        int | None,
        Query(alias="startHourBefore", ge=1, le=24),
    ] = None,
    time_zone: Annotated[str, Query(alias="timeZone")] = "UTC",
    price_min: Annotated[Decimal | None, Query(alias="priceMin", ge=0)] = None,
    price_max: Annotated[Decimal | None, Query(alias="priceMax", ge=0)] = None,
    price_mode: Annotated[
        Literal["overlap", "contained"] | None,
        Query(alias="priceMode"),
    ] = None,
    currency_code: Annotated[str | None, Query(alias="currencyCode")] = None,
    interest_codes: Annotated[list[str] | None, Query(alias="interestCode")] = None,
    dietary_codes: Annotated[list[str] | None, Query(alias="dietaryCode")] = None,
    social_codes: Annotated[list[str] | None, Query(alias="socialCode")] = None,
    accept_language: Annotated[str | None, Header()] = None,
) -> list[DiscoverPlanResponse]:
    if starts_at_from is not None and starts_at_before is not None:
        if starts_at_from >= starts_at_before:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="startsAtFrom must be earlier than startsAtBefore",
            )
    if weekdays is not None and any(day < 1 or day > 7 for day in weekdays):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="weekday must use ISO values from 1 through 7",
        )
    if start_hour_from is not None and start_hour_before is not None:
        if start_hour_from >= start_hour_before:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="startHourFrom must be earlier than startHourBefore",
            )
    has_price_range = price_min is not None or price_max is not None
    if has_price_range and (
        price_min is None
        or price_max is None
        or price_mode is None
        or price_min > price_max
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="A valid priceMin, priceMax and priceMode are required together",
        )
    if not has_price_range and price_mode is not None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="priceMode requires priceMin and priceMax",
        )
    try:
        ZoneInfo(time_zone)
    except ZoneInfoNotFoundError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Unknown timeZone",
        ) from error

    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await list_discover_plans(
        db=db,
        current_user_id=authenticated.user.id,
        locale=locale,
        city_code=city_code,
        area_names=area_names,
        starts_at_from=starts_at_from,
        starts_at_before=starts_at_before,
        weekdays=weekdays or [],
        start_hour_from=start_hour_from,
        start_hour_before=start_hour_before,
        time_zone=time_zone,
        price_min=price_min,
        price_max=price_max,
        price_mode=price_mode,
        currency_code=currency_code,
        interest_codes=interest_codes or [],
        dietary_codes=dietary_codes or [],
        social_codes=social_codes or [],
    )


@router.get(
    "/{plan_id}/sent-invitation",
    response_model=SentInvitationDetailResponse,
    summary="获取当前用户发出的聚餐邀请",
)
async def get_sent_invitation(
    plan_id: UUID,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> SentInvitationDetailResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    detail = await get_sent_invitation_detail(
        db=db,
        current_user_id=authenticated.user.id,
        plan_public_id=plan_id,
        locale=locale,
    )
    if detail is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Sent invitation not found",
        )
    return detail


@router.get(
    "/{plan_id}",
    response_model=PlanDetailResponse,
    summary="获取计划详情",
    description="按当前用户关系返回计划详情和可执行操作。",
)
async def get_plan(
    plan_id: UUID,
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> PlanDetailResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    detail = await get_plan_detail(
        db=db,
        current_user_id=authenticated.user.id,
        plan_public_id=plan_id,
        locale=locale,
    )
    if detail is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Plan not found")
    return detail


def _raise_plan_action_error(error: PlanActionError) -> None:
    status_code = (
        status.HTTP_404_NOT_FOUND
        if error.code == "PLAN_NOT_FOUND"
        else status.HTTP_409_CONFLICT
    )
    raise HTTPException(status_code=status_code, detail=error.code)


@router.post("/{plan_id}/membership", status_code=status.HTTP_204_NO_CONTENT)
async def post_membership(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await join_plan(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "join_plan")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/{plan_id}/attendance-confirmation",
    status_code=status.HTTP_204_NO_CONTENT,
)
async def post_attendance_confirmation(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await confirm_plan_attendance(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "confirm_plan_attendance")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/{plan_id}/check-in", status_code=status.HTTP_204_NO_CONTENT)
async def post_check_in(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await check_in_to_plan(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "check_in_to_plan")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/{plan_id}/finish", status_code=status.HTTP_204_NO_CONTENT)
async def post_finish(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await finish_plan(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "finish_plan")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/{plan_id}/restaurant-booking",
    status_code=status.HTTP_204_NO_CONTENT,
)
async def post_restaurant_booking(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await mark_restaurant_booked(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "mark_restaurant_booked")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.delete("/{plan_id}/membership", status_code=status.HTTP_204_NO_CONTENT)
async def delete_membership(
    plan_id: UUID,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await cancel_plan_membership(db, authenticated.user.id, plan_id)
        await publish_plan_change(db, plan_id, authenticated.user.id, "cancel_plan_membership")
    except PlanActionError as error:
        _raise_plan_action_error(error)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
