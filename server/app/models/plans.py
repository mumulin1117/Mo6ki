from datetime import datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    Column,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    LargeBinary,
    Numeric,
    PrimaryKeyConstraint,
    Table,
    Text,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, column_property, mapped_column

from app.db.base import Base


class Location(Base):
    __tablename__ = "locations"
    __table_args__ = (
        CheckConstraint(
            "country_code ~ '^[A-Z]{2}$'",
            name="locations_country_code_format_check",
        ),
        CheckConstraint(
            "char_length(btrim(city_code)) between 1 and 50",
            name="locations_city_code_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(city_name)) between 1 and 100",
            name="locations_city_name_length_check",
        ),
        CheckConstraint(
            "area_name is null or char_length(btrim(area_name)) between 1 and 100",
            name="locations_area_name_length_check",
        ),
        CheckConstraint(
            "address is null or char_length(btrim(address)) between 1 and 300",
            name="locations_address_length_check",
        ),
        Index("locations_city_code_idx", "city_code"),
        Index("locations_country_city_idx", "country_code", "city_code"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    country_code: Mapped[str] = mapped_column(Text, nullable=False)
    city_code: Mapped[str] = mapped_column(Text, nullable=False)
    city_name: Mapped[str] = mapped_column(Text, nullable=False)
    area_name: Mapped[str | None] = mapped_column(Text)
    address: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


location_translations = Table(
    "location_translations",
    Base.metadata,
    Column(
        "location_id",
        BigInteger,
        ForeignKey("locations.id", ondelete="CASCADE"),
        nullable=False,
    ),
    Column("locale", Text, nullable=False),
    Column("city_name", Text, nullable=False),
    Column("area_name", Text),
    PrimaryKeyConstraint(
        "location_id",
        "locale",
        name="location_translations_pkey",
    ),
    CheckConstraint(
        "locale ~ '^[a-z]{2}(-[A-Za-z0-9]{2,8})*$'",
        name="location_translations_locale_format_check",
    ),
    CheckConstraint(
        "char_length(btrim(city_name)) between 1 and 100",
        name="location_translations_city_name_length_check",
    ),
    CheckConstraint(
        "area_name is null or char_length(btrim(area_name)) between 1 and 100",
        name="location_translations_area_name_length_check",
    ),
    Index("location_translations_locale_idx", "locale"),
)


class Venue(Base):
    __tablename__ = "venues"
    __table_args__ = (
        UniqueConstraint(
            "provider",
            "provider_place_id",
            name="venues_provider_place_key",
        ),
        CheckConstraint(
            "char_length(btrim(provider)) between 1 and 50",
            name="venues_provider_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(provider_place_id)) between 1 and 255",
            name="venues_provider_place_id_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(name)) between 1 and 120",
            name="venues_name_length_check",
        ),
        Index("venues_location_id_idx", "location_id"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    provider: Mapped[str] = mapped_column(Text, nullable=False)
    provider_place_id: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    location_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("locations.id", ondelete="RESTRICT"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class Plan(Base):
    __tablename__ = "plans"
    __table_args__ = (
        UniqueConstraint("public_id", name="plans_public_id_key"),
        CheckConstraint(
            "cover_jpeg IS NULL OR (cover_image_url IS NULL AND octet_length(cover_jpeg) BETWEEN 4 AND 1572864)",
            name="plans_uploaded_cover_check",
        ),
        CheckConstraint(
            "kind = lower(btrim(kind)) and "
            "kind ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name="plans_kind_format_check",
        ),
        CheckConstraint(
            "char_length(btrim(title)) between 1 and 120",
            name="plans_title_length_check",
        ),
        CheckConstraint(
            "description is null or char_length(description) <= 2000",
            name="plans_description_length_check",
        ),
        CheckConstraint(
            "cover_image_url is null or "
            "(char_length(cover_image_url) <= 2048 and "
            "cover_image_url ~ '^https?://[^[:space:]]+$')",
            name="plans_cover_image_url_format_check",
        ),
        CheckConstraint(
            "ends_at is null or ends_at > starts_at",
            name="plans_time_range_check",
        ),
        CheckConstraint(
            "capacity >= 2",
            name="plans_capacity_check",
        ),
        CheckConstraint(
            "join_policy in ('automatic', 'invite_only')",
            name="plans_join_policy_check",
        ),
        CheckConstraint(
            "status in "
            "('draft', 'open', 'confirmed', 'in_progress', "
            "'completed', 'cancelled', 'suspended')",
            name="plans_status_check",
        ),
        CheckConstraint(
            "(estimated_price_min is null and estimated_price_max is null "
            "and currency_code is null) or "
            "(estimated_price_min is not null and estimated_price_max is not null "
            "and currency_code is not null)",
            name="plans_price_completeness_check",
        ),
        CheckConstraint(
            "estimated_price_min is null or estimated_price_min >= 0",
            name="plans_price_min_check",
        ),
        CheckConstraint(
            "estimated_price_max is null or "
            "estimated_price_max >= estimated_price_min",
            name="plans_price_range_check",
        ),
        CheckConstraint(
            "currency_code is null or currency_code ~ '^[A-Z]{3}$'",
            name="plans_currency_code_format_check",
        ),
        CheckConstraint("version >= 1", name="plans_version_check"),
        Index("plans_venue_id_idx", "venue_id"),
        Index("plans_host_id_idx", "host_id"),
        Index(
            "plans_open_starts_at_id_idx",
            "starts_at",
            "id",
            postgresql_where=text("status = 'open'"),
        ),
        Index(
            "plans_open_kind_starts_at_id_idx",
            "kind",
            "starts_at",
            "id",
            postgresql_where=text("status = 'open'"),
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    public_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        nullable=False,
        server_default=text("gen_random_uuid()"),
        comment="Opaque plan identifier returned by the public API.",
    )
    venue_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("venues.id", ondelete="RESTRICT"),
        nullable=False,
    )
    host_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    kind: Mapped[str] = mapped_column(Text, nullable=False)
    title: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    meeting_address: Mapped[str | None] = mapped_column(String(300))
    cover_image_url: Mapped[str | None] = mapped_column(Text)
    # 列表只取封面是否存在，图片在卡片进入可见区域时单独读取。
    cover_jpeg: Mapped[bytes | None] = mapped_column(LargeBinary, deferred=True)
    has_uploaded_cover: Mapped[bool] = column_property(cover_jpeg.is_not(None))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    ends_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    capacity: Mapped[int] = mapped_column(Integer, nullable=False)
    join_policy: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'automatic'")
    )
    status: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'draft'")
    )
    estimated_price_min: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    estimated_price_max: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    currency_code: Mapped[str | None] = mapped_column(Text)
    restaurant_booked_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True)
    )
    version: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("1")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class PlanMembership(Base):
    __tablename__ = "plan_memberships"
    __table_args__ = (
        PrimaryKeyConstraint(
            "plan_id",
            "user_id",
            name="plan_memberships_pkey",
        ),
        CheckConstraint(
            "status in ('pending', 'active', 'rejected', 'left', 'removed')",
            name="plan_memberships_status_check",
        ),
        CheckConstraint(
            "message is null or char_length(message) <= 500",
            name="plan_memberships_message_length_check",
        ),
        Index(
            "plan_memberships_user_status_plan_idx",
            "user_id",
            "status",
            "plan_id",
        ),
        Index(
            "plan_memberships_plan_status_idx",
            "plan_id",
            "status",
        ),
    )

    plan_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("plans.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    status: Mapped[str] = mapped_column(Text, nullable=False)
    message: Mapped[str | None] = mapped_column(Text)
    feedback_topic: Mapped[str | None] = mapped_column(String(24))
    feedback_text: Mapped[str | None] = mapped_column(String(1000))
    invited_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    activated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    attendance_confirmed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True)
    )
    checked_in_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class PlanReport(Base):
    __tablename__ = "plan_reports"
    __table_args__ = (
        UniqueConstraint(
            "plan_id",
            "reporter_user_id",
            name="plan_reports_plan_id_reporter_user_id_key",
        ),
        CheckConstraint(
            "category in ('inappropriate', 'harassment', 'scam', 'other')",
            name="plan_reports_category_check",
        ),
        CheckConstraint(
            "status in ('submitted', 'under_review', 'resolved', 'dismissed')",
            name="plan_reports_status_check",
        ),
        CheckConstraint(
            "details is null or char_length(details) <= 2000",
            name="plan_reports_details_length_check",
        ),
        CheckConstraint(
            "resolution_note is null or char_length(resolution_note) <= 2000",
            name="plan_reports_resolution_note_length_check",
        ),
        Index("plan_reports_reporter_user_id_idx", "reporter_user_id"),
        Index("plan_reports_plan_id_idx", "plan_id"),
        Index("plan_reports_status_created_at_idx", "status", "created_at"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    plan_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("plans.id", ondelete="RESTRICT"),
        nullable=False,
    )
    reporter_user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    category: Mapped[str] = mapped_column(Text, nullable=False)
    details: Mapped[str | None] = mapped_column(Text)
    status: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        server_default=text("'submitted'"),
    )
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    resolution_note: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class PlanInterest(Base):
    __tablename__ = "plan_interests"
    __table_args__ = (
        PrimaryKeyConstraint(
            "plan_id",
            "interest_id",
            name="plan_interests_pkey",
        ),
        Index("plan_interests_interest_id_idx", "interest_id"),
    )

    plan_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("plans.id", ondelete="CASCADE"),
        nullable=False,
    )
    interest_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("interests.id", ondelete="RESTRICT"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
