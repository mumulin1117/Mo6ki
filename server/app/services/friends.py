from dataclasses import dataclass
from datetime import UTC, date, datetime

from sqlalchemy import and_, case, delete, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.dialects.postgresql import insert as postgresql_insert
from sqlalchemy.orm import aliased

from app.models.gift import Gift, GiftSend
from app.models.identity import (
    Interest,
    Profile,
    User,
    interest_translations,
    user_blocks,
    user_friend_requests,
    user_friendships,
    user_reports,
    user_interests,
)
from app.models.plans import Location, Plan, PlanMembership, Venue, location_translations
from app.schemas.friend import FriendRequestNotice


@dataclass(frozen=True, slots=True)
class FriendPersonRecord:
    user_id: int
    age: int | None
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
    shared_dinners: list[dict]
    received_gifts: list[dict]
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


async def tablemate_relationships(
    db: AsyncSession, current_user_id: int, member_ids: list[int],
) -> dict[int, str]:
    # 历史饭局按本场成员查询，不能根据最近一场同桌或好友列表的分页推断。
    outgoing = exists().where(
        user_friend_requests.c.requester_user_id == current_user_id,
        user_friend_requests.c.recipient_user_id == Profile.user_id,
    )
    incoming = exists().where(
        user_friend_requests.c.requester_user_id == Profile.user_id,
        user_friend_requests.c.recipient_user_id == current_user_id,
    )
    relationship = case(
        (exists().where(_block_condition(current_user_id)), "unavailable"),
        (exists().where(_friendship_condition(current_user_id)), "friend"),
        (outgoing, "outgoing_request"),
        (incoming, "incoming_request"),
        else_="none",
    )
    rows = await db.execute(
        select(Profile.user_id, relationship).where(
            Profile.user_id.in_(member_ids), Profile.user_id != current_user_id,
        )
    )
    return {user_id: state for user_id, state in rows}


def _localized_interests(locale: str):
    return (
        select(func.coalesce(interest_translations.c.name, Interest.name).label("name"), Interest.icon_path)
        .select_from(Interest)
        .join(user_interests, user_interests.c.interest_id == Interest.id)
        .outerjoin(
            interest_translations,
            and_(
                interest_translations.c.interest_id == Interest.id,
                interest_translations.c.locale == locale,
            ),
        )
        .order_by(Interest.sort_order, Interest.id)
    )


def _person_columns(current_user_id: int, locale: str):
    interests = _localized_interests(locale)
    interest_name = (
        interests.with_only_columns(interests.selected_columns.name)
        .where(user_interests.c.user_id == Profile.user_id)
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
        Profile.user_id,
        Profile.birth_date,
        Profile.business_id,
        Profile.name,
        Profile.avatar_url,
        interest_name.label("interest_name"),
        interest_icon_path.label("interest_icon_path"),
        has_outgoing_request.label("has_outgoing_request"),
        has_incoming_request.label("has_incoming_request"),
    )


def _age(birthday: date | None) -> int | None:
    if birthday is None:
        return None
    today = date.today()
    return today.year - birthday.year - ((today.month, today.day) < (birthday.month, birthday.day))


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
        user_id=row.user_id,
        age=_age(row.birth_date),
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
    locale: str = "en",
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
    if not is_blocked and await db.scalar(select(exists().where(
        user_blocks.c.blocker_user_id == profile.user_id,
        user_blocks.c.blocked_user_id == current_user_id,
    ))):
        raise FriendActionError("PROFILE_NOT_FOUND")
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
            select(func.coalesce(location_translations.c.city_name, Location.city_name))
            .select_from(Location)
            .outerjoin(
                location_translations,
                and_(
                    location_translations.c.location_id == Location.id,
                    location_translations.c.locale == locale,
                ),
            )
            .where(Location.city_code == profile.city_code)
            .order_by(Location.id)
            .limit(1)
        )

    interest_rows = (
        await db.execute(
            _localized_interests(locale).where(user_interests.c.user_id == profile.user_id)
        )
    ).all()
    # 仅展示双方实际参加并完成的饭局，不公开任一方的完整行程。
    shared_dinners = []
    if dinners_together and relationship == "friend" and not profile.private_dinner_history:
        rows = await db.execute(
            select(
                Plan.id, Plan.public_id, Plan.title, Plan.starts_at, Plan.cover_image_url, Plan.has_uploaded_cover,
                Location.city_code, Location.city_name,
                func.coalesce(location_translations.c.area_name, Location.area_name,
                              location_translations.c.city_name, Location.city_name).label("area"),
            )
            .select_from(Plan)
            .join(Venue, Venue.id == Plan.venue_id)
            .join(Location, Location.id == Venue.location_id)
            .outerjoin(location_translations, and_(
                location_translations.c.location_id == Location.id,
                location_translations.c.locale == locale,
            ))
            .where(Plan.status == "completed", current_is_participant, target_is_participant)
            .order_by(Plan.starts_at.desc()).limit(50)
        )
        # 仅批量加载双方共同饭局的同桌，不展示与当前用户互相拉黑的成员。
        meals = {}
        for row in rows:
            meals[row.id] = {
                "id": row.public_id, "title": row.title, "startsAt": row.starts_at,
                "coverImageUrl": row.cover_image_url, "hasUploadedCover": row.has_uploaded_cover,
                "areaName": row.area, "cityCode": row.city_code, "city": row.city_name, "users": [],
            }
        members = await db.execute(
            select(PlanMembership.plan_id, Profile.business_id, Profile.name, Profile.avatar_url)
            .join(Profile, Profile.user_id == PlanMembership.user_id)
            .where(PlanMembership.plan_id.in_(list(meals)), PlanMembership.status == "active",
                   Profile.user_id != current_user_id, ~exists().where(_block_condition(current_user_id)))
            .order_by(PlanMembership.plan_id, PlanMembership.activated_at, Profile.user_id)
        )
        for plan_id, business_id, name, avatar_url in members:
            meals[plan_id]["users"].append({"businessId": business_id, "name": name, "avatarUrl": avatar_url})
        shared_dinners = list(meals.values())
    received_gifts = []
    if relationship != "blocked":
        rows = await db.execute(
            select(Gift.name, Gift.image_path, func.count(GiftSend.id).label("quantity"))
            .join(GiftSend, GiftSend.gift_id == Gift.id)
            .where(GiftSend.recipient_id == profile.user_id)
            .group_by(Gift.id).order_by(Gift.sort_order, Gift.id)
        )
        received_gifts = [
            dict(name=row.name, image_path=row.image_path, quantity=row.quantity) for row in rows
        ]

    return FriendProfileRecord(
        business_id=profile.business_id,
        name=profile.name,
        avatar_url=profile.avatar_url,
        age=_age(profile.birth_date),
        shared_dinners=shared_dinners,
        received_gifts=received_gifts,
        city_name=city_name,
        bio=profile.bio,
        relationship=relationship,
        dinners_together=dinners_together or 0,
        interests=[
            FriendProfileInterestRecord(name=row.name, icon_path=row.icon_path)
            for row in interest_rows
        ],
    )


async def list_friend_request_notices(
    db: AsyncSession, current_user_id: int,
) -> list[FriendRequestNotice]:
    # 直接读取待处理关系。接受、忽略或撤回后，申请自动从消息页消失。
    requests = user_friend_requests.c
    incoming = requests.recipient_user_id == current_user_id
    outgoing = requests.requester_user_id == current_user_id
    peer_id = case((incoming, requests.requester_user_id), else_=requests.recipient_user_id)
    rows = await db.execute(
        select(
            Profile.business_id, Profile.name, Profile.avatar_url,
            incoming.label("incoming"), requests.created_at,
        )
        .select_from(user_friend_requests)
        .join(Profile, Profile.user_id == peer_id)
        .join(User, User.id == Profile.user_id)
        .where(
            or_(incoming, outgoing),
            Profile.name.is_not(None),
            User.status == "active",
            ~exists().where(_block_condition(current_user_id)).correlate(Profile),
            ~exists().where(_friendship_condition(current_user_id)).correlate(Profile),
        )
        .order_by(requests.created_at.desc(), Profile.business_id)
    )
    return [FriendRequestNotice(**row) for row in rows.mappings()]


async def get_friends_overview(
    db: AsyncSession,
    current_user_id: int,
    locale: str = "en",
) -> FriendsOverviewRecord:
    person_columns = _person_columns(current_user_id, locale)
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
