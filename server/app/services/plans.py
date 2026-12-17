from collections import defaultdict
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from hashlib import sha256
from typing import Literal
from uuid import UUID, uuid4

from sqlalchemy import and_, case, exists, func, or_, select, update
from sqlalchemy.dialects.postgresql import insert as postgresql_insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.models.identity import (
    DietaryPreference,
    Interest,
    Profile,
    SocialPreference,
    user_blocks,
    user_friendships,
)
from app.models.plans import (
    Location,
    Plan,
    PlanInterest,
    PlanMembership,
    PlanReport,
    Venue,
    location_translations,
)
from app.services.friends import tablemate_relationships
from app.schemas.plan import (
    CreatePlanResponse,
    DinnerFeedback,
    PlanEditRequest,
    DiscoverPlanResponse,
    MyPlanResponse,
    PlanDetailResponse,
    PlanDetailUserResponse,
    PlanInviteeResponse,
    PlanUserResponse,
    SentInvitationDetailResponse,
    SentInvitationUserResponse,
)


class PlanReportError(Exception):
    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


async def create_plan_report(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
    category: str,
    details: str | None,
) -> tuple[int, str]:
    plan = await db.scalar(select(Plan).where(Plan.public_id == plan_public_id))
    if plan is None:
        raise PlanReportError("PLAN_NOT_FOUND")
    if plan.host_id == current_user_id:
        raise PlanReportError("PLAN_REPORT_SELF_NOT_ALLOWED")

    result = await db.execute(
        postgresql_insert(PlanReport)
        .values(
            plan_id=plan.id,
            reporter_user_id=current_user_id,
            category=category,
            details=details,
        )
        .on_conflict_do_nothing(
            index_elements=[PlanReport.plan_id, PlanReport.reporter_user_id]
        )
        .returning(PlanReport.id, PlanReport.status)
    )
    created = result.one_or_none()
    if created is None:
        raise PlanReportError("PLAN_ALREADY_REPORTED")
    await db.commit()
    return created.id, created.status


async def list_plan_invitees(
    db: AsyncSession,
    current_user_id: int,
) -> list[PlanInviteeResponse]:
    profiles = list(
        (
            await db.scalars(
                select(Profile)
                .join(
                    user_friendships,
                    or_(
                        and_(
                            user_friendships.c.user_id == current_user_id,
                            user_friendships.c.friend_user_id == Profile.user_id,
                        ),
                        and_(
                            user_friendships.c.friend_user_id == current_user_id,
                            user_friendships.c.user_id == Profile.user_id,
                        ),
                    ),
                )
                .where(
                    Profile.name.is_not(None),
                )
                .order_by(Profile.name, Profile.user_id)
            )
        ).all()
    )
    return [
        PlanInviteeResponse(
            business_id=profile.business_id,
            name=profile.name,
            avatar_url=profile.avatar_url,
        )
        for profile in profiles
    ]


def host_contact_blocked(user_id: int):
    return exists().where(or_(
        and_(user_blocks.c.blocker_user_id == Plan.host_id, user_blocks.c.blocked_user_id == user_id),
        and_(user_blocks.c.blocker_user_id == user_id, user_blocks.c.blocked_user_id == Plan.host_id),
    ))


async def get_plan_cover(db: AsyncSession, plan_id: UUID, user_id: int) -> bytes | None:
    # 私密饭局的照片仅对发起人和受邀人开放，不使用可转发的公开链接。
    participant = exists().where(
        PlanMembership.plan_id == Plan.id,
        PlanMembership.user_id == user_id,
        or_(PlanMembership.status == "active", PlanMembership.invited_at.is_not(None)),
    )
    discoverable = and_(
        Plan.join_policy == "automatic", Plan.status == "open", Plan.starts_at >= datetime.now(UTC),
    )
    blocked = host_contact_blocked(user_id)
    return await db.scalar(
        select(Plan.cover_jpeg).where(
            Plan.public_id == plan_id, ~blocked, or_(Plan.host_id == user_id, participant, discoverable),
        )
    )


async def create_plan(
    db: AsyncSession,
    current_user_id: int,
    title: str | None,
    access_mode: Literal["invitation", "public"],
    capacity: int,
    invited_business_ids: list[int],
    starts_at: datetime,
    city_code: str | None,
    city_name: str | None,
    area_name: str | None,
    venue_name: str | None,
    price_min: Decimal,
    price_max: Decimal,
    currency_code: str,
    locale: str = "en",
    cover_jpeg: bytes | None = None,
    address: str | None = None,
) -> CreatePlanResponse:
    invitee_profiles = list(
        (
            await db.scalars(
                select(Profile)
                .join(
                    user_friendships,
                    or_(
                        and_(
                            user_friendships.c.user_id == current_user_id,
                            user_friendships.c.friend_user_id == Profile.user_id,
                        ),
                        and_(
                            user_friendships.c.friend_user_id == current_user_id,
                            user_friendships.c.user_id == Profile.user_id,
                        ),
                    ),
                )
                .where(Profile.business_id.in_(invited_business_ids))
            )
        ).all()
    )
    if len(invitee_profiles) != len(invited_business_ids):
        raise PlanActionError("INVITEE_NOT_FRIEND")
    if len(invitee_profiles) + 1 > capacity:
        raise PlanActionError("CAPACITY_TOO_SMALL")

    location: Location | None = None
    if city_code is not None:
        location_query = select(Location).where(Location.city_code == city_code)
        if area_name:
            location_query = location_query.where(Location.area_name == area_name)
        location = await db.scalar(location_query.order_by(Location.area_name.is_not(None), Location.id).limit(1))
        if location is None:
            location = await db.scalar(
                select(Location)
                .where(Location.city_code == city_code)
                .order_by(Location.id)
                .limit(1)
            )
    else:
        normalized_city_name = " ".join((city_name or "").split())
        if normalized_city_name:
            city_key = normalized_city_name.lower()
            await db.scalar(select(func.pg_advisory_xact_lock(func.hashtext(city_key))))
            location = await db.scalar(
                select(Location)
                .where(func.lower(func.btrim(Location.city_name)) == city_key)
                .order_by(Location.id)
                .limit(1)
            )
            if location is None:
                location = Location(
                    country_code="ZZ",
                    city_code=f"CUSTOM_{sha256(city_key.encode()).hexdigest()[:12].upper()}",
                    city_name=normalized_city_name,
                )
                db.add(location)
                await db.flush()
    if location is None:
        raise PlanActionError("LOCATION_NOT_FOUND")

    # 仅在创建者留空时使用本地化默认名称，不改写已保存的饭局或餐厅名称。
    default_venue = {"es": "Lugar de la cena", "zh-Hans": "用餐地点"}.get(locale, "Dinner venue")
    normalized_venue_name = (venue_name or "").strip() or area_name or default_venue
    venue = await db.scalar(
        select(Venue).where(
            Venue.provider == "moki_custom",
            Venue.provider_place_id == (
                f"{current_user_id}:location:{location.id}:{normalized_venue_name.lower()}"
            ),
        )
    )
    if venue is None:
        venue = Venue(
            provider="moki_custom",
            provider_place_id=(
                f"{current_user_id}:location:{location.id}:{normalized_venue_name.lower()}"
            ),
            name=normalized_venue_name,
            location_id=location.id,
        )
        db.add(venue)
        await db.flush()

    default_title = {"es": "Cena con amigos", "zh-Hans": "好友聚餐"}.get(locale, "Dinner with friends")
    normalized_title = (title or "").strip() or default_title
    plan = Plan(
        venue_id=venue.id,
        host_id=current_user_id,
        kind="dinner",
        title=normalized_title,
        cover_jpeg=cover_jpeg,
        meeting_address=(address or "").strip(),
        starts_at=starts_at,
        capacity=capacity,
        join_policy="invite_only" if access_mode == "invitation" else "automatic",
        status="open",
        estimated_price_min=price_min,
        estimated_price_max=price_max,
        currency_code=currency_code,
    )
    db.add(plan)
    await db.flush()

    db.add(
        PlanMembership(
            plan_id=plan.id,
            user_id=current_user_id,
            status="active",
            activated_at=datetime.now(UTC),
        )
    )
    invited_at = datetime.now(UTC)
    db.add_all(
        [
            PlanMembership(
                plan_id=plan.id,
                user_id=profile.user_id,
                status="pending",
                invited_at=invited_at,
            )
            for profile in invitee_profiles
        ]
    )
    await db.commit()
    return CreatePlanResponse(id=plan.public_id)


async def managed_plan(db: AsyncSession, host_id: int, public_id: UUID) -> Plan:
    plan = await db.scalar(select(Plan).where(Plan.public_id == public_id).with_for_update())
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    if plan.host_id != host_id:
        raise PlanActionError("HOST_REQUIRED")
    if plan.status not in {"open", "confirmed"}:
        raise PlanActionError("PLAN_LOCKED")
    return plan


async def edit_plan(
    db: AsyncSession, host_id: int, public_id: UUID, data: PlanEditRequest, cover: bytes | None,
    locale: str = "en",
) -> None:
    plan = await managed_plan(db, host_id, public_id)
    if plan.version != data.version:
        raise PlanActionError("PLAN_CHANGED")
    if data.starts_at <= datetime.now(UTC):
        raise PlanActionError("START_IN_PAST")
    if (data.price_min is None) != (data.price_max is None):
        raise PlanActionError("INVALID_BUDGET")
    if data.price_min is not None and Decimal(data.price_min) > Decimal(data.price_max):
        raise PlanActionError("INVALID_BUDGET")

    venue = await db.get(Venue, plan.venue_id)
    old_address = plan.meeting_address
    if old_address is None:
        old_address = await db.scalar(select(Location.address).where(Location.id == venue.location_id))
    address = data.address or ""
    # 用户可清空餐厅名称；地点表仍需保存有效名称，沿用创建饭局的占位规则。
    venue_name = data.venue_name or {"es": "Lugar de la cena", "zh-Hans": "用餐地点"}.get(locale, "Dinner venue")
    moved = venue_name != venue.name or address != (old_address or "")
    rescheduled = data.starts_at != plan.starts_at
    if venue_name != venue.name:
        # 多场饭局可能共用地点，替换本场引用，避免改动其他饭局。
        replacement = Venue(
            provider="moki_custom", provider_place_id=str(uuid4()),
            name=venue_name, location_id=venue.location_id,
        )
        db.add(replacement)
        await db.flush()
        plan.venue_id = replacement.id
    if rescheduled and plan.ends_at:
        plan.ends_at += data.starts_at - plan.starts_at
    if moved or rescheduled:
        plan.restaurant_booked_at = None
        await db.execute(
            update(PlanMembership)
            .where(PlanMembership.plan_id == plan.id, PlanMembership.status == "active")
            .values(attendance_confirmed_at=None)
        )
    plan.title = data.title
    plan.meeting_address = address
    plan.starts_at = data.starts_at
    if data.price_min is not None:
        plan.estimated_price_min = Decimal(data.price_min)
        plan.estimated_price_max = Decimal(data.price_max)
        plan.currency_code = plan.currency_code or "USD"
    if cover is not None:
        plan.cover_image_url = None
        plan.cover_jpeg = cover
    plan.updated_at = datetime.now(UTC)
    plan.version += 1
    await db.commit()


async def invite_more(db: AsyncSession, host_id: int, public_id: UUID, business_ids: list[int]) -> set[int]:
    plan = await managed_plan(db, host_id, public_id)
    now = datetime.now(UTC)
    if plan.status != "open" or plan.starts_at <= now:
        raise PlanActionError("PLAN_NOT_OPEN")
    friends = await db.scalars(
        select(Profile.user_id).join(user_friendships, or_(
            and_(user_friendships.c.user_id == host_id, user_friendships.c.friend_user_id == Profile.user_id),
            and_(user_friendships.c.friend_user_id == host_id, user_friendships.c.user_id == Profile.user_id),
        )).where(Profile.business_id.in_(business_ids), Profile.name.is_not(None))
    )
    recipients = set(friends)
    if len(recipients) != len(set(business_ids)):
        raise PlanActionError("INVITEE_NOT_FRIEND")
    rows = await db.scalars(select(PlanMembership).where(PlanMembership.plan_id == plan.id))
    members = {row.user_id: row for row in rows}
    reserved = {key for key, row in members.items() if row.status in {"active", "pending"}}
    if len(reserved | recipients) > plan.capacity:
        raise PlanActionError("PLAN_FULL")
    new_recipients = recipients - reserved
    for user_id in new_recipients:
        member = members.get(user_id)
        if member is None:
            member = PlanMembership(plan_id=plan.id, user_id=user_id)
            db.add(member)
        member.status = "pending"
        member.invited_at = now
        member.decided_at = member.activated_at = None
        member.attendance_confirmed_at = member.checked_in_at = None
    await db.commit()
    return new_recipients


async def cancel_dinner(db: AsyncSession, host_id: int, public_id: UUID) -> None:
    plan = await managed_plan(db, host_id, public_id)
    # 保留成员和邀请记录，参与者可在历史页看到已取消状态。
    plan.status = "cancelled"
    plan.updated_at = datetime.now(UTC)
    plan.version += 1
    await db.commit()


async def save_feedback(db: AsyncSession, user_id: int, public_id: UUID, data: DinnerFeedback) -> None:
    membership = await db.scalar(
        select(PlanMembership).join(Plan, PlanMembership.plan_id == Plan.id).where(
            Plan.public_id == public_id, Plan.status == "completed",
            PlanMembership.user_id == user_id, PlanMembership.status == "active",
        )
    )
    if membership is None:
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    membership.feedback_topic = data.topic
    membership.feedback_text = data.text
    await db.commit()


async def list_my_plans(
    db: AsyncSession,
    current_user_id: int,
    locale: str,
) -> list[MyPlanResponse]:
    viewer_membership = aliased(PlanMembership)
    host_profile = aliased(Profile)
    now = datetime.now(UTC)
    rows = (
        await db.execute(
            select(
                Plan,
                Venue,
                func.coalesce(
                    location_translations.c.area_name,
                    Location.area_name,
                ).label("localized_area_name"),
                func.coalesce(location_translations.c.city_name, Location.city_name),
                Location.city_code,
                host_profile.name.label("host_name"),
                viewer_membership.status.label("viewer_membership_status"),
                viewer_membership.invited_at.label("viewer_invited_at"),
            )
            .join(Venue, Venue.id == Plan.venue_id)
            .join(Location, Location.id == Venue.location_id)
            .join(host_profile, host_profile.user_id == Plan.host_id)
            .outerjoin(
                viewer_membership,
                and_(
                    viewer_membership.plan_id == Plan.id,
                    viewer_membership.user_id == current_user_id,
                ),
            )
            .outerjoin(
                location_translations,
                and_(
                    location_translations.c.location_id == Location.id,
                    location_translations.c.locale == locale,
                ),
            )
            .where(
                or_(
                    Plan.host_id == current_user_id,
                    viewer_membership.status.in_(("pending", "active")),
                    and_(
                        viewer_membership.status == "rejected",
                        viewer_membership.invited_at.is_not(None),
                    ),
                ),
                or_(viewer_membership.status == "active", ~host_contact_blocked(current_user_id)),
                Plan.status.in_(
                    ("open", "confirmed", "in_progress", "completed", "cancelled")
                ),
            )
            .order_by(Plan.starts_at, Plan.id)
        )
    ).all()

    result: list[MyPlanResponse] = []
    for plan, venue, area_name, city, city_code, host_name, membership_status, invited_at in rows:
        viewer_is_host = plan.host_id == current_user_id
        # 到点后仍可签到，已成桌的饭局由实际结束或取消操作归档。
        if plan.status == "completed" and not viewer_is_host and membership_status != "active":
            continue
        is_past = plan.status in {"completed", "cancelled"} or (
            plan.status == "open" and plan.starts_at <= now
        )
        # 发起的饭局和已接受的邀请属于自己的行程，邀请栏只展示收到的邀请。
        if is_past:
            category = "past"
        elif not viewer_is_host and invited_at and membership_status in {"pending", "rejected"}:
            category = "invitations"
        else:
            category = "upcoming"
        result.append(
            MyPlanResponse(
                id=plan.public_id,
                title=plan.title,
                has_uploaded_cover=plan.has_uploaded_cover,
                cover_image_url=plan.cover_image_url,
                starts_at=plan.starts_at,
                area_name=area_name,
                venue_name=venue.name,
                host_name=host_name,
                city=city,
                city_code=city_code,
                viewer_invited=invited_at is not None,
                category=category,
                status=plan.status,
                join_policy=plan.join_policy,
                viewer_is_host=viewer_is_host,
                viewer_membership_status=membership_status,
            )
        )
    return result


class PlanActionError(Exception):
    def __init__(self, code: str) -> None:
        self.code = code
        super().__init__(code)


async def list_discover_plans(
    db: AsyncSession,
    current_user_id: int,
    locale: str,
    city_code: str | None = None,
    starts_at_from: datetime | None = None,
    starts_at_before: datetime | None = None,
    weekdays: list[int] | None = None,
    start_hour_from: int | None = None,
    start_hour_before: int | None = None,
    time_zone: str = "UTC",
    price_min: Decimal | None = None,
    price_max: Decimal | None = None,
    price_mode: Literal["overlap", "contained"] | None = None,
    currency_code: str | None = None,
    interest_codes: list[str] | None = None,
    dietary_codes: list[str] | None = None,
    social_codes: list[str] | None = None,
    limit: int = 50,
    area_names: list[str] | None = None,
) -> list[DiscoverPlanResponse]:
    # 只统计已经入座的成员。缺少资料时也要保留这条成员记录，避免把已占的座位当成空座。
    active_user_count = (
        select(func.count(PlanMembership.user_id))
        .select_from(PlanMembership)
        .outerjoin(Profile, Profile.user_id == PlanMembership.user_id)
        .where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.status == "active",
        )
        # 头像字段只允许有效格式的链接或空值。人数不一致时子查询无结果，整场不进入推荐。
        .having(func.count(Profile.avatar_url) == func.count(PlanMembership.user_id))
        .correlate(Plan)
        .scalar_subquery()
    )
    current_user_has_relation = exists().where(
        PlanMembership.plan_id == Plan.id,
        PlanMembership.user_id == current_user_id,
        PlanMembership.status == "active",
    )

    query = (
        select(
            Plan,
            Venue,
            Location,
            func.coalesce(
                location_translations.c.city_name,
                Location.city_name,
            ).label("localized_city_name"),
            func.coalesce(
                location_translations.c.area_name,
                Location.area_name,
            ).label("localized_area_name"),
            active_user_count.label("active_user_count"),
        )
        .join(Venue, Venue.id == Plan.venue_id)
        .join(Location, Location.id == Venue.location_id)
        .outerjoin(
            location_translations,
            and_(
                location_translations.c.location_id == Location.id,
                location_translations.c.locale == locale,
            ),
        )
        .where(
            Plan.status == "open",
            Plan.join_policy == "automatic",
            Plan.starts_at >= datetime.now(UTC),
            or_(Plan.cover_jpeg.is_not(None), Plan.cover_image_url.like("https://%")),
            active_user_count.between(1, Plan.capacity - 1),
            ~current_user_has_relation,
            ~host_contact_blocked(current_user_id),
        )
    )
    if city_code is not None:
        query = query.where(Location.city_code == city_code)
    if area_names:
        query = query.where(Location.area_name.in_(area_names))
    if starts_at_from is not None:
        query = query.where(Plan.starts_at >= starts_at_from)
    if starts_at_before is not None:
        query = query.where(Plan.starts_at < starts_at_before)

    local_starts_at = func.timezone(time_zone, Plan.starts_at)
    if weekdays:
        query = query.where(func.extract("isodow", local_starts_at).in_(weekdays))
    if start_hour_from is not None:
        query = query.where(
            func.extract("hour", local_starts_at) >= start_hour_from
        )
    if start_hour_before is not None:
        query = query.where(
            func.extract("hour", local_starts_at) < start_hour_before
        )

    if price_min is not None and price_max is not None:
        if price_mode == "contained":
            query = query.where(
                Plan.estimated_price_min >= price_min,
                Plan.estimated_price_max <= price_max,
            )
        else:
            query = query.where(
                Plan.estimated_price_max >= price_min,
                Plan.estimated_price_min <= price_max,
            )
        if currency_code is not None:
            query = query.where(Plan.currency_code == currency_code)

    if interest_codes:
        matching_interest = exists().where(
            PlanInterest.plan_id == Plan.id,
            PlanInterest.interest_id == Interest.id,
            Interest.code.in_(interest_codes),
        )
        query = query.where(matching_interest)
    if dietary_codes:
        matching_dietary_preference = exists().where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.status == "active",
            Profile.user_id == PlanMembership.user_id,
            DietaryPreference.id == Profile.dietary_preference_id,
            DietaryPreference.code.in_(dietary_codes),
        )
        query = query.where(matching_dietary_preference)
    if social_codes:
        matching_social_preference = exists().where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.status == "active",
            Profile.user_id == PlanMembership.user_id,
            SocialPreference.id == Profile.social_preference_id,
            SocialPreference.code.in_(social_codes),
        )
        query = query.where(matching_social_preference)

    query = query.order_by(Plan.starts_at, Plan.id).limit(limit)

    rows = list((await db.execute(query)).all())
    if not rows:
        return []

    plan_ids = [plan.id for plan, _, _, _, _, _ in rows]
    user_rows = (
        await db.execute(
            select(PlanMembership.plan_id, Profile)
            .join(Profile, Profile.user_id == PlanMembership.user_id)
            .join(Plan, Plan.id == PlanMembership.plan_id)
            .where(
                PlanMembership.plan_id.in_(plan_ids),
                PlanMembership.status == "active",
            )
            .order_by(
                PlanMembership.plan_id,
                case((PlanMembership.user_id == Plan.host_id, 0), else_=1),
                PlanMembership.activated_at.asc().nulls_last(),
                PlanMembership.created_at,
                PlanMembership.user_id,
            )
        )
    ).all()
    users_by_plan: dict[int, list[PlanUserResponse]] = defaultdict(list)
    dietary_codes_by_plan: dict[int, set[str]] = defaultdict(set)
    social_codes_by_plan: dict[int, set[str]] = defaultdict(set)
    for plan_id, profile in user_rows:
        users_by_plan[plan_id].append(
            PlanUserResponse(
                business_id=profile.business_id,
                name=profile.name,
                avatar_url=profile.avatar_url,
            )
        )

    preference_rows = (
        await db.execute(
            select(
                PlanMembership.plan_id,
                DietaryPreference.code,
                SocialPreference.code,
            )
            .join(Profile, Profile.user_id == PlanMembership.user_id)
            .outerjoin(
                DietaryPreference,
                DietaryPreference.id == Profile.dietary_preference_id,
            )
            .outerjoin(
                SocialPreference,
                SocialPreference.id == Profile.social_preference_id,
            )
            .where(
                PlanMembership.plan_id.in_(plan_ids),
                PlanMembership.status == "active",
            )
        )
    ).all()
    for plan_id, dietary_code, social_code in preference_rows:
        if dietary_code is not None:
            dietary_codes_by_plan[plan_id].add(dietary_code)
        if social_code is not None:
            social_codes_by_plan[plan_id].add(social_code)

    interest_rows = (
        await db.execute(
            select(PlanInterest.plan_id, Interest.code)
            .join(Interest, Interest.id == PlanInterest.interest_id)
            .where(PlanInterest.plan_id.in_(plan_ids))
            .order_by(PlanInterest.plan_id, Interest.sort_order, Interest.id)
        )
    ).all()
    interest_codes_by_plan: dict[int, list[str]] = defaultdict(list)
    for plan_id, interest_code in interest_rows:
        interest_codes_by_plan[plan_id].append(interest_code)

    return [
        DiscoverPlanResponse(
            id=plan.public_id,
            kind=plan.kind,
            title=plan.title,
            description=plan.description,
            has_uploaded_cover=plan.has_uploaded_cover,
            cover_image_url=plan.cover_image_url,
            country_code=location.country_code,
            city_code=location.city_code,
            city=localized_city_name,
            area_name=localized_area_name,
            address=location.address,
            venue_name=venue.name,
            starts_at=plan.starts_at,
            ends_at=plan.ends_at,
            capacity=plan.capacity,
            active_user_count=count,
            remaining_capacity=plan.capacity - count,
            join_policy=plan.join_policy,
            price_min=_format_price(plan.estimated_price_min),
            price_max=_format_price(plan.estimated_price_max),
            currency_code=plan.currency_code,
            interest_codes=interest_codes_by_plan[plan.id],
            dietary_codes=sorted(dietary_codes_by_plan[plan.id]),
            social_codes=sorted(social_codes_by_plan[plan.id]),
            users=users_by_plan[plan.id],
        )
        for (
            plan,
            venue,
            location,
            localized_city_name,
            localized_area_name,
            count,
        ) in rows
    ]


async def get_sent_invitation_detail(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
    locale: str = "en",
) -> SentInvitationDetailResponse | None:
    row = (
        await db.execute(
            select(Plan, func.coalesce(location_translations.c.city_name, Location.city_name))
            .select_from(Plan)
            .join(Venue, Venue.id == Plan.venue_id)
            .join(Location, Location.id == Venue.location_id)
            .outerjoin(
                location_translations,
                and_(
                    location_translations.c.location_id == Location.id,
                    location_translations.c.locale == locale,
                ),
            )
            .where(
                Plan.public_id == plan_public_id,
                Plan.host_id == current_user_id,
            )
        )
    ).one_or_none()
    if row is None:
        return None
    plan, city_name = row
    invitee_rows = (
        await db.execute(
            select(PlanMembership, Profile)
            .join(Profile, Profile.user_id == PlanMembership.user_id)
            .where(
                PlanMembership.plan_id == plan.id,
                PlanMembership.invited_at.is_not(None),
            )
            .order_by(PlanMembership.created_at, PlanMembership.user_id)
        )
    ).all()
    status_map = {
        "pending": "pending",
        "active": "accepted",
        "rejected": "declined",
        "left": "declined",
        "removed": "declined",
    }
    return SentInvitationDetailResponse(
        id=plan.public_id,
        title=plan.title,
        starts_at=plan.starts_at,
        city=city_name,
        capacity=plan.capacity,
        invitees=[
            SentInvitationUserResponse(
                business_id=profile.business_id,
                name=profile.name,
                avatar_url=profile.avatar_url,
                status="cancelled" if plan.status == "cancelled" else status_map[membership.status],
            )
            for membership, profile in invitee_rows
        ],
    )


async def get_plan_detail(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
    locale: str,
) -> PlanDetailResponse | None:
    active_user_count = (
        select(func.count(PlanMembership.user_id))
        .where(
            PlanMembership.plan_id == Plan.id,
            PlanMembership.status == "active",
        )
        .correlate(Plan)
        .scalar_subquery()
    )
    row = (
        await db.execute(
            select(
                Plan,
                Venue,
                Location,
                func.coalesce(
                    location_translations.c.city_name,
                    Location.city_name,
                ).label("localized_city_name"),
                func.coalesce(
                    location_translations.c.area_name,
                    Location.area_name,
                ).label("localized_area_name"),
                active_user_count.label("active_user_count"),
                host_contact_blocked(current_user_id).label("blocked"),
            )
            .join(Venue, Venue.id == Plan.venue_id)
            .join(Location, Location.id == Venue.location_id)
            .outerjoin(
                location_translations,
                and_(
                    location_translations.c.location_id == Location.id,
                    location_translations.c.locale == locale,
                ),
            )
            .where(Plan.public_id == plan_public_id)
        )
    ).one_or_none()
    if row is None:
        return None

    plan, venue, location, localized_city_name, localized_area_name, count, blocked = row
    membership_rows = (
        await db.execute(
            select(PlanMembership, Profile)
            .join(Profile, Profile.user_id == PlanMembership.user_id)
            .where(
                PlanMembership.plan_id == plan.id,
                or_(
                    PlanMembership.status.in_(("active", "pending")),
                    PlanMembership.user_id == current_user_id,
                ),
            )
            .order_by(
                case((PlanMembership.user_id == plan.host_id, 0), else_=1),
                PlanMembership.activated_at.asc().nulls_last(),
                PlanMembership.created_at,
                PlanMembership.user_id,
            )
        )
    ).all()
    viewer_membership = next(
        (
            membership
            for membership, _ in membership_rows
            if membership.user_id == current_user_id
        ),
        None,
    )
    viewer_is_active = viewer_membership is not None and viewer_membership.status == "active"
    viewer_is_host = plan.host_id == current_user_id
    invited = viewer_membership is not None and viewer_membership.invited_at is not None
    if blocked and not viewer_is_active and not viewer_is_host:
        return None
    if not viewer_is_active and not viewer_is_host and not invited:
        if plan.join_policy != "automatic" or plan.status != "open":
            return None
    if not viewer_is_active and not viewer_is_host and plan.status == "completed":
        return None

    active_memberships = [
        membership
        for membership, _ in membership_rows
        if membership.status == "active"
    ]
    active_participants = [
        membership
        for membership in active_memberships
        if membership.user_id != plan.host_id
    ]
    all_members_attendance_confirmed = (
        count == plan.capacity
        and all(
            membership.attendance_confirmed_at is not None
            for membership in active_participants
        )
    )
    check_in_available_at = plan.starts_at - timedelta(minutes=30)
    now = datetime.now(UTC)

    if plan.status == "cancelled":
        display_state = "cancelled"
    elif plan.status == "open" and plan.starts_at <= now:
        display_state = "expired"
    elif viewer_membership is not None and viewer_membership.status == "pending":
        display_state = "invitation_pending"
    elif viewer_membership is not None and viewer_membership.status == "rejected":
        display_state = "invitation_declined"
    elif plan.status == "completed" and viewer_is_active:
        display_state = "completed"
    elif viewer_is_host:
        display_state = "host_managing"
    elif viewer_is_active:
        if viewer_membership.checked_in_at is not None:
            display_state = "checked_in"
        elif viewer_membership.attendance_confirmed_at is not None:
            display_state = "attendance_confirmed"
        elif plan.status in {"confirmed", "in_progress"}:
            display_state = "confirmed"
        elif viewer_membership.invited_at is not None:
            display_state = "invitation_accepted"
        else:
            display_state = "matching"
    else:
        display_state = "joinable"

    venue_details_visible = viewer_is_host or (
        viewer_is_active
        and plan.status in {"confirmed", "in_progress", "completed"}
    )
    relationships = {}
    if viewer_is_active and plan.status in {"confirmed", "in_progress", "completed"}:
        member_ids = [member.user_id for member in active_memberships]
        relationships = await tablemate_relationships(db, current_user_id, member_ids)
    users = [
        PlanDetailUserResponse(
            relationship=relationships.get(membership.user_id),
            business_id=profile.business_id,
            name=profile.name,
            avatar_url=profile.avatar_url,
            is_host=membership.user_id == plan.host_id,
            is_viewer=membership.user_id == current_user_id,
            attendance_confirmed_at=membership.attendance_confirmed_at,
            checked_in_at=membership.checked_in_at,
        )
        for membership, profile in membership_rows
        if membership.status == "active"
        or (
            display_state in {"invitation_pending", "invitation_declined"}
            and (
                membership.status == "pending"
                or membership.user_id == current_user_id
            )
        )
    ]
    invitees = []
    if viewer_is_host:
        sent = await get_sent_invitation_detail(db, current_user_id, plan.public_id, locale)
        if sent:
            invitees = sent.invitees
    # 待回复的邀请占用可邀请名额，只有已接受的成员计入成桌人数。
    pending_count = sum(1 for guest in invitees if guest.status == "pending")
    can_manage = viewer_is_host and plan.status in {"open", "confirmed"} and display_state != "expired"
    feedback = None
    if viewer_membership and viewer_membership.feedback_text:
        feedback = DinnerFeedback(topic=viewer_membership.feedback_topic, text=viewer_membership.feedback_text)
    return PlanDetailResponse(
        join_policy=plan.join_policy,
        version=plan.version, can_edit=can_manage and plan.starts_at > now, can_cancel_dinner=can_manage,
        can_invite=can_manage and plan.status == "open" and count + pending_count < plan.capacity,
        invitees=invitees, feedback=feedback,
        id=plan.public_id,
        kind=plan.kind,
        title=plan.title,
        description=plan.description,
        has_uploaded_cover=plan.has_uploaded_cover,
        cover_image_url=plan.cover_image_url,
        status=plan.status,
        display_state=display_state,
        country_code=location.country_code,
        city_code=location.city_code,
        city=localized_city_name,
        area_name=localized_area_name,
        venue_name=venue.name if venue_details_visible else None,
        address=(plan.meeting_address if plan.meeting_address is not None else location.address) if venue_details_visible else None,
        venue_details_visible=venue_details_visible,
        restaurant_booked_at=plan.restaurant_booked_at,
        starts_at=plan.starts_at,
        ends_at=plan.ends_at,
        capacity=plan.capacity,
        active_user_count=count,
        remaining_capacity=max(0, plan.capacity - count),
        price_min=_format_price(plan.estimated_price_min),
        price_max=_format_price(plan.estimated_price_max),
        currency_code=plan.currency_code,
        viewer_membership_status=(viewer_membership.status if viewer_membership else None),
        viewer_is_host=viewer_is_host,
        viewer_checked_in_at=(viewer_membership.checked_in_at if viewer_membership else None),
        viewer_attendance_confirmed_at=(
            viewer_membership.attendance_confirmed_at if viewer_membership else None
        ),
        all_members_attendance_confirmed=all_members_attendance_confirmed,
        can_join=(
            plan.status == "open"
            and plan.starts_at > now
            and not viewer_is_host
            and (
                (plan.join_policy == "invite_only"
                 and viewer_membership is not None
                 and viewer_membership.status == "pending")
                or
                (plan.join_policy == "automatic"
                 and (
                     viewer_membership is None
                     or viewer_membership.status in {"pending", "rejected", "left", "removed"}
                 ))
            )
            and count < plan.capacity
        ),
        can_confirm_attendance=(
            viewer_is_active
            and not viewer_is_host
            and plan.status == "confirmed"
            and viewer_membership.attendance_confirmed_at is None
        ),
        can_cancel_membership=(
            viewer_is_active
            and not viewer_is_host
            and plan.status in {"open", "confirmed"}
            and viewer_membership.checked_in_at is None
        ),
        can_check_in=(
            viewer_is_active
            and plan.status in {"confirmed", "in_progress"}
            and (viewer_is_host or viewer_membership.attendance_confirmed_at is not None)
            and viewer_membership.checked_in_at is None
            and all_members_attendance_confirmed
            and now >= check_in_available_at
        ),
        can_finish=(
            viewer_is_host
            and viewer_is_active
            and plan.status == "in_progress"
            and viewer_membership.checked_in_at is not None
        ),
        can_mark_restaurant_booked=(
            viewer_is_host
            and viewer_is_active
            and plan.status == "confirmed"
            and plan.restaurant_booked_at is None
        ),
        users=users,
    )


async def join_plan(db: AsyncSession, current_user_id: int, plan_public_id: UUID) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    if plan.status != "open" or plan.starts_at <= datetime.now(UTC):
        raise PlanActionError("PLAN_NOT_OPEN")
    if await db.scalar(select(host_contact_blocked(current_user_id)).select_from(Plan).where(Plan.id == plan.id)):
        raise PlanActionError("PLAN_NOT_FOUND")

    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
        )
    )
    if membership is not None and membership.status == "active":
        raise PlanActionError("MEMBERSHIP_EXISTS")
    if plan.join_policy == "invite_only" and (
        membership is None or membership.status != "pending"
    ):
        raise PlanActionError("INVITATION_REQUIRED")

    count = await db.scalar(
        select(func.count(PlanMembership.user_id)).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.status == "active",
        )
    )
    if (count or 0) >= plan.capacity:
        raise PlanActionError("PLAN_FULL")

    now = datetime.now(UTC)
    if membership is None:
        membership = PlanMembership(
            plan_id=plan.id,
            user_id=current_user_id,
            status="active",
            decided_at=now,
            activated_at=now,
        )
        db.add(membership)
    else:
        membership.status = "active"
        membership.decided_at = now
        membership.activated_at = now
        membership.attendance_confirmed_at = None
        membership.checked_in_at = None

    if (count or 0) + 1 == plan.capacity:
        active_memberships = await db.scalars(
            select(PlanMembership).where(
                PlanMembership.plan_id == plan.id,
                PlanMembership.status == "active",
            )
        )
        for active_membership in active_memberships:
            active_membership.attendance_confirmed_at = None
        plan.status = "confirmed"
        plan.version += 1
    await db.commit()


async def confirm_plan_attendance(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
        )
    )
    if membership is None:
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    if membership.status != "active":
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    if plan.host_id == current_user_id:
        raise PlanActionError("HOST_ATTENDANCE_IMPLICIT")
    if plan.status != "confirmed":
        raise PlanActionError("ATTENDANCE_CONFIRMATION_UNAVAILABLE")
    if membership.attendance_confirmed_at is None:
        membership.attendance_confirmed_at = datetime.now(UTC)
    await db.commit()


async def check_in_to_plan(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
        )
    )
    if membership is None or membership.status != "active":
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    if plan.status not in {"confirmed", "in_progress"}:
        raise PlanActionError("CHECK_IN_UNAVAILABLE")
    if current_user_id != plan.host_id and membership.attendance_confirmed_at is None:
        raise PlanActionError("ATTENDANCE_CONFIRMATION_REQUIRED")
    active_participants = list(
        (
            await db.scalars(
                select(PlanMembership).where(
                    PlanMembership.plan_id == plan.id,
                    PlanMembership.status == "active",
                    PlanMembership.user_id != plan.host_id,
                )
            )
        ).all()
    )
    if len(active_participants) + 1 != plan.capacity:
        raise PlanActionError("CHECK_IN_UNAVAILABLE")
    if any(
        participant.attendance_confirmed_at is None
        for participant in active_participants
    ):
        raise PlanActionError("ALL_ATTENDANCE_CONFIRMATIONS_REQUIRED")
    if datetime.now(UTC) < plan.starts_at - timedelta(minutes=30):
        raise PlanActionError("CHECK_IN_TOO_EARLY")
    if membership.checked_in_at is None:
        membership.checked_in_at = datetime.now(UTC)
    if plan.status == "confirmed":
        plan.status = "in_progress"
        plan.version += 1
    await db.commit()


async def finish_plan(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
            PlanMembership.status == "active",
        )
    )
    if membership is None or plan.host_id != current_user_id:
        raise PlanActionError("HOST_REQUIRED")
    if plan.status != "in_progress" or membership.checked_in_at is None:
        raise PlanActionError("FINISH_UNAVAILABLE")
    plan.status = "completed"
    plan.version += 1
    await db.commit()


async def mark_restaurant_booked(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
            PlanMembership.status == "active",
        )
    )
    if membership is None or plan.host_id != current_user_id:
        raise PlanActionError("HOST_REQUIRED")
    if plan.status != "confirmed":
        raise PlanActionError("RESTAURANT_BOOKING_UNAVAILABLE")
    if plan.restaurant_booked_at is None:
        plan.restaurant_booked_at = datetime.now(UTC)
        plan.version += 1
    await db.commit()


async def cancel_plan_membership(
    db: AsyncSession,
    current_user_id: int,
    plan_public_id: UUID,
) -> None:
    plan = await db.scalar(
        select(Plan).where(Plan.public_id == plan_public_id).with_for_update()
    )
    if plan is None:
        raise PlanActionError("PLAN_NOT_FOUND")
    membership = await db.scalar(
        select(PlanMembership).where(
            PlanMembership.plan_id == plan.id,
            PlanMembership.user_id == current_user_id,
        )
    )
    if membership is None:
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    if plan.status not in {"open", "confirmed"}:
        raise PlanActionError("CANCEL_UNAVAILABLE")
    if membership.status == "pending":
        membership.status = "rejected"
        membership.decided_at = datetime.now(UTC)
        await db.commit()
        return
    if membership.status == "rejected":
        return
    if membership.status != "active":
        raise PlanActionError("MEMBERSHIP_REQUIRED")
    if plan.host_id == current_user_id:
        raise PlanActionError("HOST_CANNOT_LEAVE")
    if membership.checked_in_at is not None:
        raise PlanActionError("CHECKED_IN_MEMBER_CANNOT_CANCEL")
    membership.status = "rejected" if membership.invited_at is not None else "left"
    membership.decided_at = datetime.now(UTC)
    membership.attendance_confirmed_at = None
    membership.checked_in_at = None
    if plan.status == "confirmed":
        plan.status = "open"
        plan.version += 1
        active_memberships = await db.scalars(
            select(PlanMembership).where(
                PlanMembership.plan_id == plan.id,
                PlanMembership.status == "active",
            )
        )
        for active_membership in active_memberships:
            active_membership.attendance_confirmed_at = None
    await db.commit()


def _format_price(value) -> str | None:
    if value is None:
        return None
    return format(value, "f")
