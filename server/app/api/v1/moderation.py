from datetime import UTC, datetime
from typing import Annotated

from sqlalchemy import select

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import ModerationAdmin, get_authenticated_session, get_moderation_admin
from app.api.v1.chats import manager
from app.db.session import get_db
from app.models.moderation import SupportRequest
from app.schemas.moderation import (
    SupportCreate, SupportReply, SupportResponse,
    AccountActionRequest,
    AccountActionResponse,
    AppealCreateRequest,
    AppealResponse,
    AppealReviewRequest,
    ModerationReportResponse,
    ReportReviewRequest,
    SafetyEventCreateRequest,
    SafetyEventResponse,
    SafetyEventUpdateRequest,
)
from app.services.auth import AuthenticatedSession
from app.services.moderation import (
    ModerationError,
    apply_account_action,
    create_appeal,
    create_safety_event,
    list_appeals,
    list_reports,
    list_safety_events,
    list_user_appeals,
    list_user_safety_events,
    review_appeal,
    review_report,
    update_safety_event,
)


router = APIRouter()


def _appeal_response(appeal) -> AppealResponse:
    return AppealResponse(
        id=appeal.id,
        status=appeal.status,
        reason=appeal.reason,
        review_note=appeal.review_note,
        created_at=appeal.created_at,
        reviewed_at=appeal.reviewed_at,
    )


def _safety_response(event) -> SafetyEventResponse:
    return SafetyEventResponse(
        id=event.id,
        category=event.category,
        severity=event.severity,
        status=event.status,
        details=event.details,
        assigned_to=event.assigned_to,
        resolution_note=event.resolution_note,
        created_at=event.created_at,
        resolved_at=event.resolved_at,
    )


@router.post("/appeals", response_model=AppealResponse, status_code=status.HTTP_201_CREATED)
async def submit_appeal(
    payload: AppealCreateRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> AppealResponse:
    try:
        appeal = await create_appeal(db, authenticated.user.id, payload.reason)
    except ModerationError as error:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(error)) from error
    return _appeal_response(appeal)


@router.get("/appeals", response_model=list[AppealResponse])
async def get_my_appeals(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[AppealResponse]:
    return [_appeal_response(item) for item in await list_user_appeals(db, authenticated.user.id)]


@router.post("/safety-events", response_model=SafetyEventResponse, status_code=status.HTTP_201_CREATED)
async def submit_safety_event(
    payload: SafetyEventCreateRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> SafetyEventResponse:
    event = await create_safety_event(
        db, authenticated.user.id, payload.category, payload.details
    )
    return _safety_response(event)


@router.get("/safety-events", response_model=list[SafetyEventResponse])
async def get_my_safety_events(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[SafetyEventResponse]:
    return [
        _safety_response(item)
        for item in await list_user_safety_events(db, authenticated.user.id)
    ]


@router.get("/admin/reports", response_model=list[ModerationReportResponse])
async def get_reports_for_review(
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    report_status: Annotated[str | None, Query(alias="status")] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 100,
) -> list[ModerationReportResponse]:
    return [
        ModerationReportResponse(
            reference=record.reference,
            kind=record.kind,
            reporter_user_id=record.reporter_user_id,
            subject_reference=record.subject_reference,
            category=record.category,
            details=record.details,
            status=record.status,
            resolution_note=record.resolution_note,
            created_at=record.created_at,
            reviewed_at=record.reviewed_at,
        )
        for record in await list_reports(db, report_status, limit)
    ]


@router.patch("/admin/reports/{reference}", status_code=status.HTTP_204_NO_CONTENT)
async def patch_report(
    reference: str,
    payload: ReportReviewRequest,
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> Response:
    try:
        await review_report(db, reference, payload.status, payload.resolution_note)
    except (ModerationError, ValueError) as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/admin/users/{user_id}/actions", response_model=AccountActionResponse)
async def create_account_action(
    user_id: int,
    payload: AccountActionRequest,
    admin: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> AccountActionResponse:
    try:
        account_status = await apply_account_action(
            db,
            user_id,
            payload.action,
            payload.reason,
            admin.actor,
            payload.source_type,
            payload.source_reference,
        )
    except ModerationError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    return AccountActionResponse(user_id=user_id, status=account_status, action=payload.action)


@router.get("/admin/appeals", response_model=list[AppealResponse])
async def get_appeals_for_review(
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    appeal_status: Annotated[str | None, Query(alias="status")] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 100,
) -> list[AppealResponse]:
    return [_appeal_response(item) for item in await list_appeals(db, appeal_status, limit)]


@router.patch("/admin/appeals/{appeal_id}", response_model=AppealResponse)
async def patch_appeal(
    appeal_id: int,
    payload: AppealReviewRequest,
    admin: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> AppealResponse:
    try:
        appeal = await review_appeal(
            db, appeal_id, payload.decision, payload.review_note, admin.actor
        )
    except ModerationError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    return _appeal_response(appeal)


@router.get("/admin/safety-events", response_model=list[SafetyEventResponse])
async def get_safety_events_for_review(
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    event_status: Annotated[str | None, Query(alias="status")] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 100,
) -> list[SafetyEventResponse]:
    return [_safety_response(item) for item in await list_safety_events(db, event_status, limit)]


@router.patch("/admin/safety-events/{event_id}", response_model=SafetyEventResponse)
async def patch_safety_event(
    event_id: int,
    payload: SafetyEventUpdateRequest,
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> SafetyEventResponse:
    try:
        event = await update_safety_event(
            db,
            event_id,
            payload.status,
            payload.severity,
            payload.assigned_to,
            payload.resolution_note,
        )
    except ModerationError as error:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(error)) from error
    return _safety_response(event)


@router.post("/support", response_model=SupportResponse, status_code=201)
async def submit_support_request(
    payload: SupportCreate,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> SupportRequest:
    ticket = SupportRequest(user_id=authenticated.user.id, message=payload.message)
    db.add(ticket)
    await db.commit()
    return ticket


@router.get("/support", response_model=list[SupportResponse])
async def my_support_requests(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[SupportRequest]:
    rows = await db.scalars(select(SupportRequest).where(
        SupportRequest.user_id == authenticated.user.id
    ).order_by(SupportRequest.id.desc()).limit(100))
    return list(rows)


@router.get("/admin/support", response_model=list[SupportResponse])
async def pending_support_requests(
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[SupportRequest]:
    rows = await db.scalars(select(SupportRequest).where(
        SupportRequest.replied_at.is_(None)
    ).order_by(SupportRequest.id).limit(100))
    return list(rows)


@router.put("/admin/support/{request_id}/reply", response_model=SupportResponse)
async def reply_to_support_request(
    request_id: int,
    payload: SupportReply,
    _: Annotated[ModerationAdmin, Depends(get_moderation_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> SupportRequest:
    ticket = await db.get(SupportRequest, request_id, with_for_update=True)
    if ticket is None:
        raise HTTPException(404, detail="REQUEST_NOT_FOUND")
    if ticket.replied_at is not None:
        raise HTTPException(409, detail="ALREADY_REPLIED")
    ticket.reply = payload.reply
    ticket.replied_at = datetime.now(UTC)
    await db.commit()
    await manager.send_to_users([ticket.user_id], {"type": "support.replied"})
    return ticket
