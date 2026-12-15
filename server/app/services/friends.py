from dataclasses import dataclass
from datetime import UTC, date, datetime

from sqlalchemy import and_, delete, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.dialects.postgresql import insert as postgresql_insert
from sqlalchemy.orm import aliased

from app.models.identity import (
    Interest,
    Profile,
    user_blocks,
    user_friend_requests,
    user_friendships,
    user_reports,
    user_interests,
)
from app.models.plans import Location, Plan, PlanMembership


@dataclass(frozen=True, slots=True)
class FriendPersonRecord:
    business_id: int
    name: str
    avatar_url: str | None
    interest_name: str | None
    interest_icon_path: str | None
    relationship: str


@dataclass(frozen=True, slots=True)
class FriendsOverviewRecord:
    friends: list[FriendPersonRecord]
    recent_tablemates: list[FriendPersonRecord]
    incoming_requests: list[FriendPersonRecord]


@dataclass(frozen=True, slots=True)
class FriendProfileInterestRecord:
    name: str
    icon_path: str | None


@dataclass(frozen=True, slots=True)
class FriendProfileRecord:
    business_id: int
    name: str
    avatar_url: str | None
    age: int | None
    city_name: str | None
    bio: str | None
    relationship: str
    dinners_together: int
    interests: list[FriendProfileInterestRecord]


class FriendActionError(Exception):
    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


def _friendship_condition(current_user_id: int):
    return or_(
        and_(
            user_friendships.c.user_id == current_user_id,
            user_friendships.c.friend_user_id == Profile.user_id,
        ),
        and_(
            user_friendships.c.friend_user_id == current_user_id,
            user_friendships.c.user_id == Profile.user_id,
        ),
    )


def _block_condition(current_user_id: int):
    return or_(
        and_(
            user_blocks.c.blocker_user_id == current_user_id,
            user_blocks.c.blocked_user_id == Profile.user_id,
        ),
        and_(
            user_blocks.c.blocker_user_id == Profile.user_id,
            user_blocks.c.blocked_user_id == current_user_id,
        ),
    )


def _person_columns(current_user_id: int):
    interest_name = (
        select(Interest.name)
        .join(user_interests, user_interests.c.interest_id == Interest.id)
        .where(user_interests.c.user_id == Profile.user_id)
        .order_by(Interest.sort_order, Interest.id)
        .limit(1)
        .correlate(Profile)
        .scalar_subquery()
    )
    interest_icon_path = (
        select(Interest.icon_path)
        .join(user_interests, user_interests.c.interest_id == Interest.id)
        .where(user_interests.c.user_id == Profile.user_id)
        .order_by(Interest.sort_order, Interest.id)
        .limit(1)
        .correlate(Profile)
        .scalar_subquery()
    )
    has_outgoing_request = (
        exists()
        .where(
            user_friend_requests.c.requester_user_id == current_user_id,
            user_friend_requests.c.recipient_user_id == Profile.user_id,
        )
        .correlate(Profile)
    )
    has_incoming_request = (
        exists()
        .where(
            user_friend_requests.c.requester_user_id == Profile.user_id,
            user_friend_requests.c.recipient_user_id == current_user_id,
        )
        .correlate(Profile)
    )
    return (
        Profile.business_id,
        Profile.name,
        Profile.avatar_url,
        interest_name.label("interest_name"),
        interest_icon_path.label("interest_icon_path"),
        has_outgoing_request.label("has_outgoing_request"),
        has_incoming_request.label("has_incoming_request"),
    )


def _record(row, relationship: str | None = None) -> FriendPersonRecord:
    resolved_relationship = relationship
    if resolved_relationship is None:
        if row.has_outgoing_request:
            resolved_relationship = "outgoing_request"
        elif row.has_incoming_request:
            resolved_relationship = "incoming_request"
        else:
            resolved_relationship = "none"
    return FriendPersonRecord(
        business_id=row.business_id,
        name=row.name,
        avatar_url=row.avatar_url,
        interest_name=row.interest_name,
        interest_icon_path=row.interest_icon_path,
        relationship=resolved_relationship,
    )


async def get_friend_profile(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
) -> FriendProfileRecord:
    profile = await db.scalar(
        select(Profile).where(
            Profile.business_id == target_business_id,
            Profile.user_id != current_user_id,
            Profile.name.is_not(None),
        )
    )
    if profile is None or profile.name is None:
        raise FriendActionError("PROFILE_NOT_FOUND")

    lower_id, upper_id = sorted((current_user_id, profile.user_id))
    is_blocked = await db.scalar(
        select(
            exists().where(
                user_blocks.c.blocker_user_id == current_user_id,
                user_blocks.c.blocked_user_id == profile.user_id,
            )
        )
    )
    is_friend = await db.scalar(
        select(
            exists().where(
                user_friendships.c.user_id == lower_id,
                user_friendships.c.friend_user_id == upper_id,
            )
        )
    )
    has_outgoing_request = await db.scalar(
        select(
            exists().where(
                user_friend_requests.c.requester_user_id == current_user_id,
                user_friend_requests.c.recipient_user_id == profile.user_id,
            )
        )
    )
    has_incoming_request = await db.scalar(
        select(
            exists().where(
                user_friend_requests.c.requester_user_id == profile.user_id,
                user_friend_requests.c.recipient_user_id == current_user_id,
            )
        )
    )
    if is_blocked:
        relationship = "blocked"
    elif is_friend:
        relationship = "friend"
    elif has_outgoing_request:
        relationship = "outgoing_request"
    elif has_incoming_request:
        relationship = "incoming_request"
    else:
        relationship = "none"

    current_is_participant = or_(
        Plan.host_id == current_user_id,
        exists().where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.user_id == current_user_id,
            PlanMembership.status == "active",
        ),
    )
    target_is_participant = or_(
        Plan.host_id == profile.user_id,
        exists().where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.user_id == profile.user_id,
            PlanMembership.status == "active",
        ),
    )
    dinners_together = await db.scalar(
        select(func.count(Plan.id)).where(
            Plan.status == "completed",
            current_is_participant,
            target_is_participant,
        )
    )

    city_name = None
    if profile.city_code:
        city_name = await db.scalar(
            select(Location.city_name)
            .where(Location.city_code == profile.city_code)
            .order_by(Location.id)
            .limit(1)
        )

    interest_rows = (
        await db.execute(
            select(Interest.name, Interest.icon_path)
            .join(user_interests, user_interests.c.interest_id == Interest.id)
            .where(user_interests.c.user_id == profile.user_id)
            .order_by(Interest.sort_order, Interest.id)
        )
    ).all()
    age = None
    if profile.birth_date is not None:
        today = date.today()
        age = today.year - profile.birth_date.year - (
            (today.month, today.day)
            < (profile.birth_date.month, profile.birth_date.day)
        )

    return FriendProfileRecord(
        business_id=profile.business_id,
        name=profile.name,
        avatar_url=profile.avatar_url,
        age=age,
        city_name=city_name,
        bio=profile.bio,
        relationship=relationship,
        dinners_together=dinners_together or 0,
        interests=[
            FriendProfileInterestRecord(name=row.name, icon_path=row.icon_path)
            for row in interest_rows
        ],
    )


async def get_friends_overview(
    db: AsyncSession,
    current_user_id: int,
) -> FriendsOverviewRecord:
    person_columns = _person_columns(current_user_id)
    friend_rows = (
        await db.execute(
            select(*person_columns)
            .join(user_friendships, _friendship_condition(current_user_id))
            .where(
                Profile.name.is_not(None),
                ~exists().where(_block_condition(current_user_id)).correlate(Profile),
            )
            .order_by(Profile.name, Profile.user_id)
            .limit(50)
        )
    ).all()

    latest_plan = aliased(Plan)
    current_membership = (
        exists()
        .where(
            PlanMembership.plan_id == latest_plan.id,
            PlanMembership.user_id == current_user_id,
            PlanMembership.status == "active",
        )
        .correlate(latest_plan)
    )
    latest_plan_id = (
        select(latest_plan.id)
        .where(
            latest_plan.status == "completed",
            or_(latest_plan.host_id == current_user_id, current_membership),
        )
        .order_by(latest_plan.starts_at.desc(), latest_plan.id.desc())
        .limit(1)
        .correlate(None)
        .scalar_subquery()
    )
    is_latest_plan_host = (
        exists()
        .where(
            Plan.id == latest_plan_id,
            Plan.host_id == Profile.user_id,
        )
        .correlate(Profile)
    )
    is_latest_plan_member = (
        exists()
        .where(
            PlanMembership.plan_id == latest_plan_id,
            PlanMembership.user_id == Profile.user_id,
            PlanMembership.status == "active",
        )
        .correlate(Profile)
    )
    recent_rows = (
        await db.execute(
            select(*person_columns)
            .where(
                Profile.user_id != current_user_id,
                Profile.name.is_not(None),
                or_(is_latest_plan_host, is_latest_plan_member),
                ~exists()
                .where(_friendship_condition(current_user_id))
                .correlate(Profile),
                ~exists().where(_block_condition(current_user_id)).correlate(Profile),
            )
            .order_by(Profile.name, Profile.user_id)
            .limit(50)
        )
    ).all()

    incoming_rows = (
        await db.execute(
            select(*person_columns)
            .join(
                user_friend_requests,
                user_friend_requests.c.requester_user_id == Profile.user_id,
            )
            .where(
                user_friend_requests.c.recipient_user_id == current_user_id,
                ~exists().where(_block_condition(current_user_id)).correlate(Profile),
            )
            .order_by(user_friend_requests.c.created_at.desc())
            .limit(20)
        )
    ).all()

    return FriendsOverviewRecord(
        friends=[_record(row, "friend") for row in friend_rows],
        recent_tablemates=[_record(row) for row in recent_rows],
        incoming_requests=[_record(row, "incoming_request") for row in incoming_rows],
    )


async def send_friend_request(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
) -> None:
    target_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == target_business_id)
    )
    if target_user_id is None or target_user_id == current_user_id:
        raise FriendActionError("PROFILE_NOT_FOUND")

    block_exists = await db.scalar(
        select(
            exists().where(
                or_(
                    and_(
                        user_blocks.c.blocker_user_id == current_user_id,
                        user_blocks.c.blocked_user_id == target_user_id,
                    ),
                    and_(
                        user_blocks.c.blocker_user_id == target_user_id,
                        user_blocks.c.blocked_user_id == current_user_id,
                    ),
                )
            )
        )
    )
    if block_exists:
        raise FriendActionError("PROFILE_NOT_AVAILABLE")

    lower_id, upper_id = sorted((current_user_id, target_user_id))
    await db.scalar(
        select(func.pg_advisory_xact_lock(func.hashtext(f"{lower_id}:{upper_id}")))
    )
    friendship_exists = await db.scalar(
        select(
            exists().where(
                user_friendships.c.user_id == lower_id,
                user_friendships.c.friend_user_id == upper_id,
            )
        )
    )
    if friendship_exists:
        return

    reverse_request_exists = await db.scalar(
        select(
            exists().where(
                user_friend_requests.c.requester_user_id == target_user_id,
                user_friend_requests.c.recipient_user_id == current_user_id,
            )
        )
    )
    if reverse_request_exists:
        await _create_friendship(db, current_user_id, target_user_id)
        await db.execute(
            delete(user_friend_requests).where(
                user_friend_requests.c.requester_user_id == target_user_id,
                user_friend_requests.c.recipient_user_id == current_user_id,
            )
        )
        await db.commit()
        return

    await db.execute(
        postgresql_insert(user_friend_requests)
        .values(
            requester_user_id=current_user_id,
            recipient_user_id=target_user_id,
        )
        .on_conflict_do_nothing()
    )
    await db.commit()


async def accept_friend_request(
    db: AsyncSession,
    current_user_id: int,
    requester_business_id: int,
) -> None:
    requester_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == requester_business_id)
    )
    if requester_user_id is None:
        raise FriendActionError("REQUEST_NOT_FOUND")
    request = await db.execute(
        select(
            user_friend_requests.c.requester_user_id,
            user_friend_requests.c.recipient_user_id,
        )
        .where(
            user_friend_requests.c.requester_user_id == requester_user_id,
            user_friend_requests.c.recipient_user_id == current_user_id,
        )
        .with_for_update()
    )
    if request.first() is None:
        raise FriendActionError("REQUEST_NOT_FOUND")
    await _create_friendship(db, current_user_id, requester_user_id)
    await db.execute(
        delete(user_friend_requests).where(
            user_friend_requests.c.requester_user_id == requester_user_id,
            user_friend_requests.c.recipient_user_id == current_user_id,
        )
    )
    await db.commit()


async def dismiss_friend_request(
    db: AsyncSession,
    current_user_id: int,
    requester_business_id: int,
) -> None:
    requester_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == requester_business_id)
    )
    if requester_user_id is None:
        return
    await db.execute(
        delete(user_friend_requests).where(
            user_friend_requests.c.requester_user_id == requester_user_id,
            user_friend_requests.c.recipient_user_id == current_user_id,
        )
    )
    await db.commit()


async def cancel_friend_request(
    db: AsyncSession,
    current_user_id: int,
    recipient_business_id: int,
) -> None:
    recipient_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == recipient_business_id)
    )
    if recipient_user_id is None:
        return
    await db.execute(
        delete(user_friend_requests).where(
            user_friend_requests.c.requester_user_id == current_user_id,
            user_friend_requests.c.recipient_user_id == recipient_user_id,
        )
    )
    await db.commit()


async def block_user(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
) -> None:
    target_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == target_business_id)
    )
    if target_user_id is None or target_user_id == current_user_id:
        raise FriendActionError("PROFILE_NOT_FOUND")
    lower_id, upper_id = sorted((current_user_id, target_user_id))
    await db.execute(
        postgresql_insert(user_blocks)
        .values(
            blocker_user_id=current_user_id,
            blocked_user_id=target_user_id,
        )
        .on_conflict_do_nothing()
    )
    await db.execute(
        delete(user_friendships).where(
            user_friendships.c.user_id == lower_id,
            user_friendships.c.friend_user_id == upper_id,
        )
    )
    await db.execute(
        delete(user_friend_requests).where(
            or_(
                and_(
                    user_friend_requests.c.requester_user_id == current_user_id,
                    user_friend_requests.c.recipient_user_id == target_user_id,
                ),
                and_(
                    user_friend_requests.c.requester_user_id == target_user_id,
                    user_friend_requests.c.recipient_user_id == current_user_id,
                ),
            )
        )
    )
    await db.commit()


async def remove_friend(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
) -> None:
    target_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == target_business_id)
    )
    if target_user_id is None:
        return
    lower_id, upper_id = sorted((current_user_id, target_user_id))
    await db.execute(
        delete(user_friendships).where(
            user_friendships.c.user_id == lower_id,
            user_friendships.c.friend_user_id == upper_id,
        )
    )
    await db.commit()


async def report_user(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
    category: str,
    details: str | None,
) -> None:
    target_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == target_business_id)
    )
    if target_user_id is None or target_user_id == current_user_id:
        raise FriendActionError("PROFILE_NOT_FOUND")
    await db.execute(
        postgresql_insert(user_reports)
        .values(
            reporter_user_id=current_user_id,
            reported_user_id=target_user_id,
            category=category,
            details=details,
            status="submitted",
        )
        .on_conflict_do_update(
            index_elements=[
                user_reports.c.reporter_user_id,
                user_reports.c.reported_user_id,
            ],
            set_={
                "category": category,
                "details": details,
                "status": "submitted",
                "reviewed_at": None,
                "resolution_note": None,
                "updated_at": datetime.now(UTC),
            },
        )
    )
    await db.commit()


async def unblock_user(
    db: AsyncSession,
    current_user_id: int,
    target_business_id: int,
) -> None:
    target_user_id = await db.scalar(
        select(Profile.user_id).where(Profile.business_id == target_business_id)
    )
    if target_user_id is None:
        return
    await db.execute(
        delete(user_blocks).where(
            user_blocks.c.blocker_user_id == current_user_id,
            user_blocks.c.blocked_user_id == target_user_id,
        )
    )
    await db.commit()


async def _create_friendship(
    db: AsyncSession,
    first_user_id: int,
    second_user_id: int,
) -> None:
    lower_id, upper_id = sorted((first_user_id, second_user_id))
    await db.execute(
        postgresql_insert(user_friendships)
        .values(user_id=lower_id, friend_user_id=upper_id)
        .on_conflict_do_nothing()
    )
