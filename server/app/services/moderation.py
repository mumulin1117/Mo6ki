from dataclasses import dataclass
from datetime import UTC, datetime

from sqlalchemy import delete, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.identity import AuthSession, User, user_reports
from app.models.moderation import AccountAppeal, ModerationAction, SafetyEvent
from app.models.plans import PlanReport


class ModerationError(Exception):
    pass


@dataclass(frozen=True, slots=True)
class ModerationReportRecord:
    reference: str
    kind: str
    reporter_user_id: int
    subject_reference: str
    category: str
    details: str | None
    status: str
    resolution_note: str | None
    created_at: datetime
    reviewed_at: datetime | None


async def create_appeal(db: AsyncSession, user_id: int, reason: str) -> AccountAppeal:
    existing = await db.scalar(
        select(AccountAppeal).where(
            AccountAppeal.user_id == user_id,
            AccountAppeal.status.in_(("submitted", "under_review")),
        )
    )
    if existing is not None:
        raise ModerationError("OPEN_APPEAL_ALREADY_EXISTS")
    appeal = AccountAppeal(user_id=user_id, reason=reason.strip())
    db.add(appeal)
    await db.flush()
    await db.commit()
    await db.refresh(appeal)
    return appeal


async def list_user_appeals(db: AsyncSession, user_id: int) -> list[AccountAppeal]:
    return list(
        (
            await db.scalars(
                select(AccountAppeal)
                .where(AccountAppeal.user_id == user_id)
                .order_by(AccountAppeal.created_at.desc(), AccountAppeal.id.desc())
            )
        ).all()
    )


async def create_safety_event(
    db: AsyncSession, user_id: int, category: str, details: str
) -> SafetyEvent:
    severity = "high" if category in {"threat", "self_harm"} else "medium"
    event = SafetyEvent(
        reporter_user_id=user_id,
        category=category,
        details=details.strip(),
        severity=severity,
    )
    db.add(event)
    await db.flush()
    await db.commit()
    await db.refresh(event)
    return event


async def list_user_safety_events(
    db: AsyncSession, user_id: int
) -> list[SafetyEvent]:
    return list(
        (
            await db.scalars(
                select(SafetyEvent)
                .where(SafetyEvent.reporter_user_id == user_id)
                .order_by(SafetyEvent.created_at.desc(), SafetyEvent.id.desc())
            )
        ).all()
    )


async def list_reports(
    db: AsyncSession, status: str | None, limit: int
) -> list[ModerationReportRecord]:
    user_query = select(user_reports)
    plan_query = select(PlanReport)
    if status is not None:
        user_query = user_query.where(user_reports.c.status == status)
        plan_query = plan_query.where(PlanReport.status == status)
    user_rows = (
        await db.execute(user_query.order_by(user_reports.c.created_at.desc()).limit(limit))
    ).mappings().all()
    plan_rows = (
        await db.scalars(plan_query.order_by(PlanReport.created_at.desc()).limit(limit))
    ).all()
    records = [
        ModerationReportRecord(
            reference=f"user:{row['reporter_user_id']}:{row['reported_user_id']}",
            kind="user",
            reporter_user_id=row["reporter_user_id"],
            subject_reference=str(row["reported_user_id"]),
            category=row["category"],
            details=row["details"],
            status=row["status"],
            resolution_note=row["resolution_note"],
            created_at=row["created_at"],
            reviewed_at=row["reviewed_at"],
        )
        for row in user_rows
    ]
    records.extend(
        ModerationReportRecord(
            reference=f"plan:{report.id}",
            kind="plan",
            reporter_user_id=report.reporter_user_id,
            subject_reference=str(report.plan_id),
            category=report.category,
            details=report.details,
            status=report.status,
            resolution_note=report.resolution_note,
            created_at=report.created_at,
            reviewed_at=report.reviewed_at,
        )
        for report in plan_rows
    )
    records.sort(key=lambda item: (item.created_at, item.reference), reverse=True)
    return records[:limit]


async def review_report(
    db: AsyncSession,
    reference: str,
    status: str,
    resolution_note: str | None,
) -> None:
    now = datetime.now(UTC)
    parts = reference.split(":")
    if len(parts) == 3 and parts[0] == "user":
        result = await db.execute(
            update(user_reports)
            .where(
                user_reports.c.reporter_user_id == int(parts[1]),
                user_reports.c.reported_user_id == int(parts[2]),
            )
            .values(
                status=status,
                resolution_note=resolution_note,
                reviewed_at=now,
                updated_at=now,
            )
        )
    elif len(parts) == 2 and parts[0] == "plan":
        result = await db.execute(
            update(PlanReport)
            .where(PlanReport.id == int(parts[1]))
            .values(
                status=status,
                resolution_note=resolution_note,
                reviewed_at=now,
                updated_at=now,
            )
        )
    else:
        raise ModerationError("INVALID_REPORT_REFERENCE")
    if result.rowcount == 0:
        raise ModerationError("REPORT_NOT_FOUND")
    await db.commit()


async def apply_account_action(
    db: AsyncSession,
    user_id: int,
    action: str,
    reason: str,
    actor: str,
    source_type: str | None,
    source_reference: str | None,
) -> str:
    user = await db.get(User, user_id, with_for_update=True)
    if user is None or user.status == "deleted":
        raise ModerationError("USER_NOT_FOUND")
    status_by_action = {
        "restrict": "restricted",
        "suspend": "suspended",
        "reinstate": "active",
    }
    user.status = status_by_action[action]
    user.updated_at = datetime.now(UTC)
    db.add(ModerationAction(
        subject_user_id=user_id,
        action=action,
        reason=reason.strip(),
        actor=actor,
        source_type=source_type,
        source_reference=source_reference,
    ))
    if action == "suspend":
        await db.execute(delete(AuthSession).where(AuthSession.user_id == user_id))
    await db.commit()
    return user.status


async def list_appeals(
    db: AsyncSession, status: str | None, limit: int
) -> list[AccountAppeal]:
    query = select(AccountAppeal)
    if status is not None:
        query = query.where(AccountAppeal.status == status)
    return list(
        (
            await db.scalars(
                query.order_by(AccountAppeal.created_at.desc()).limit(limit)
            )
        ).all()
    )


async def review_appeal(
    db: AsyncSession,
    appeal_id: int,
    decision: str,
    review_note: str | None,
    actor: str,
) -> AccountAppeal:
    appeal = await db.get(AccountAppeal, appeal_id, with_for_update=True)
    if appeal is None:
        raise ModerationError("APPEAL_NOT_FOUND")
    now = datetime.now(UTC)
    appeal.status = decision
    appeal.review_note = review_note
    appeal.reviewed_by = actor
    appeal.reviewed_at = now
    appeal.updated_at = now
    if decision == "upheld":
        user = await db.get(User, appeal.user_id, with_for_update=True)
        if user is not None and user.status != "deleted":
            user.status = "active"
            user.updated_at = now
            db.add(ModerationAction(
                subject_user_id=appeal.user_id,
                action="reinstate",
                reason=review_note or "Appeal upheld",
                actor=actor,
                source_type="appeal",
                source_reference=str(appeal.id),
            ))
    await db.commit()
    await db.refresh(appeal)
    return appeal


async def list_safety_events(
    db: AsyncSession, status: str | None, limit: int
) -> list[SafetyEvent]:
    query = select(SafetyEvent)
    if status is not None:
        query = query.where(SafetyEvent.status == status)
    return list(
        (
            await db.scalars(
                query.order_by(SafetyEvent.created_at.desc()).limit(limit)
            )
        ).all()
    )


async def update_safety_event(
    db: AsyncSession,
    event_id: int,
    status: str,
    severity: str,
    assigned_to: str | None,
    resolution_note: str | None,
) -> SafetyEvent:
    event = await db.get(SafetyEvent, event_id, with_for_update=True)
    if event is None:
        raise ModerationError("SAFETY_EVENT_NOT_FOUND")
    now = datetime.now(UTC)
    event.status = status
    event.severity = severity
    event.assigned_to = assigned_to
    event.resolution_note = resolution_note
    event.resolved_at = now if status in {"resolved", "closed"} else None
    event.updated_at = now
    await db.commit()
    await db.refresh(event)
    return event
