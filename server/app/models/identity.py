from datetime import date, datetime
from uuid import UUID

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Column,
    Date,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    PrimaryKeyConstraint,
    Table,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import CITEXT, UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base


def _preference_table_args(table_name: str) -> tuple[CheckConstraint, ...]:
    return (
        CheckConstraint(
            "code = lower(btrim(code)) and "
            "code ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name=f"{table_name}_code_format_check",
        ),
        CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name=f"{table_name}_name_length_check",
        ),
        CheckConstraint(
            "description is null or char_length(description) <= 500",
            name=f"{table_name}_description_length_check",
        ),
        CheckConstraint(
            "sort_order >= 0",
            name=f"{table_name}_sort_order_check",
        ),
    )


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        UniqueConstraint("email", name="users_email_key"),
        CheckConstraint(
            "status in ('active', 'restricted', 'suspended', 'deletion_pending', 'deleted')",
            name="users_status_check",
        ),
        CheckConstraint(
            "email is null or length(btrim(email::text)) > 0",
            name="users_email_not_blank_check",
        ),
        CheckConstraint(
            "email is null or email::text = lower(btrim(email::text))",
            name="users_email_canonical_check",
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
        comment="Internal database user ID. Never expose through the public API.",
    )
    email: Mapped[str | None] = mapped_column(
        CITEXT,
        comment=(
            "Canonical account email. Nullable because an Apple identity may not "
            "supply it on a later authorization."
        ),
    )
    status: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'active'")
    )
    email_verified_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True)
    )
    last_active_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    profile: Mapped["Profile | None"] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    identities: Mapped[list["AuthIdentity"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    sessions: Mapped[list["AuthSession"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    interests: Mapped[list["Interest"]] = relationship(
        secondary="user_interests",
        back_populates="users",
    )
    food_restrictions: Mapped[list["FoodRestriction"]] = relationship(
        secondary="user_food_restrictions",
        back_populates="users",
    )
    languages: Mapped[list["Language"]] = relationship(
        secondary="user_languages",
        back_populates="users",
    )


class AuthIdentity(Base):
    __tablename__ = "auth_identities"
    __table_args__ = (
        CheckConstraint(
            "provider in ('email', 'apple')",
            name="auth_identities_provider_check",
        ),
        UniqueConstraint(
            "provider",
            "provider_subject",
            name="auth_identities_provider_subject_key",
        ),
        UniqueConstraint(
            "user_id", "provider", name="auth_identities_user_provider_key"
        ),
        CheckConstraint(
            "length(btrim(provider_subject)) > 0",
            name="auth_identities_subject_not_blank_check",
        ),
        CheckConstraint(
            "provider <> 'email' or provider_subject = lower(btrim(provider_subject))",
            name="auth_identities_email_subject_canonical_check",
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    provider: Mapped[str] = mapped_column(Text, nullable=False)
    provider_subject: Mapped[str] = mapped_column(
        Text,
        nullable=False,
        comment="Canonical email for email auth; verified Apple sub claim for Apple auth.",
    )
    apple_refresh_token: Mapped[str | None] = mapped_column(
        Text,
        comment="Encrypted Apple refresh token; populated only for Apple identities.",
    )
    verified_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    last_authenticated_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True)
    )

    user: Mapped[User] = relationship(back_populates="identities")


class Profile(Base):
    __tablename__ = "profiles"
    __table_args__ = (
        UniqueConstraint("business_id", name="profiles_business_id_key"),
        CheckConstraint(
            "business_id >= 60000",
            name="profiles_business_id_range_check",
        ),
        CheckConstraint(
            "name is null or char_length(btrim(name)) between 1 and 50",
            name="profiles_name_length_check",
        ),
        CheckConstraint(
            "bio is null or char_length(bio) <= 500",
            name="profiles_bio_length_check",
        ),
        CheckConstraint(
            "avatar_url is null or "
            "(char_length(avatar_url) <= 2048 and "
            "avatar_url ~ '^https?://[^[:space:]]+$')",
            name="profiles_avatar_url_format_check",
        ),
        CheckConstraint(
            "food_restriction_notes is null or "
            "char_length(food_restriction_notes) <= 300",
            name="profiles_food_restriction_notes_length_check",
        ),
        Index("profiles_meal_price_preference_id_idx", "meal_price_preference_id"),
        Index("profiles_dietary_preference_id_idx", "dietary_preference_id"),
        Index("profiles_social_preference_id_idx", "social_preference_id"),
    )

    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    )
    business_id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True, start=60000),
        nullable=False,
        comment="Sequential public profile identifier. Never use for authorization.",
    )
    name: Mapped[str | None] = mapped_column(Text)
    birth_date: Mapped[date | None] = mapped_column(Date)
    bio: Mapped[str | None] = mapped_column(Text)
    avatar_url: Mapped[str | None] = mapped_column(Text)
    city_code: Mapped[str | None] = mapped_column(Text)
    meal_price_preference_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("meal_price_preferences.id", ondelete="RESTRICT"),
    )
    dietary_preference_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("dietary_preferences.id", ondelete="RESTRICT"),
    )
    social_preference_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("social_preferences.id", ondelete="RESTRICT"),
    )
    food_restriction_notes: Mapped[str | None] = mapped_column(Text)
    dinner_notifications: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("true"))
    private_dinner_history: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default=text("false"))
    community_rules_version: Mapped[str | None] = mapped_column(Text)
    community_rules_accepted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )

    user: Mapped[User] = relationship(back_populates="profile")
    meal_price_preference: Mapped["MealPricePreference | None"] = relationship()
    dietary_preference: Mapped["DietaryPreference | None"] = relationship()
    social_preference: Mapped["SocialPreference | None"] = relationship()


class Interest(Base):
    __tablename__ = "interests"
    __table_args__ = (
        UniqueConstraint("code", name="interests_code_key"),
        CheckConstraint(
            "icon_path is null or "
            "(char_length(icon_path) between 1 and 100 and "
            "icon_path ~ '^[a-z0-9][a-z0-9_-]{0,49}\\.png$')",
            name="interests_icon_path_format_check",
        ),
        *_preference_table_args("interests"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    icon_path: Mapped[str | None] = mapped_column(
        Text,
        comment="Server-hosted icon filename resolved to a URL by the API.",
    )
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )

    users: Mapped[list[User]] = relationship(
        secondary="user_interests",
        back_populates="interests",
    )


class MealPricePreference(Base):
    __tablename__ = "meal_price_preferences"
    __table_args__ = (
        UniqueConstraint("code", name="meal_price_preferences_code_key"),
        *_preference_table_args("meal_price_preferences"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class DietaryPreference(Base):
    __tablename__ = "dietary_preferences"
    __table_args__ = (
        UniqueConstraint("code", name="dietary_preferences_code_key"),
        *_preference_table_args("dietary_preferences"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class FoodRestriction(Base):
    __tablename__ = "food_restrictions"
    __table_args__ = (
        UniqueConstraint("code", name="food_restrictions_code_key"),
        *_preference_table_args("food_restrictions"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )

    users: Mapped[list[User]] = relationship(
        secondary="user_food_restrictions",
        back_populates="food_restrictions",
    )


class Language(Base):
    __tablename__ = "languages"
    __table_args__ = (
        UniqueConstraint("code", name="languages_code_key"),
        *_preference_table_args("languages"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )

    users: Mapped[list[User]] = relationship(
        secondary="user_languages",
        back_populates="languages",
    )


class SocialPreference(Base):
    __tablename__ = "social_preferences"
    __table_args__ = (
        UniqueConstraint("code", name="social_preferences_code_key"),
        *_preference_table_args("social_preferences"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger, Identity(always=True), primary_key=True
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[str | None] = mapped_column(Text)
    sort_order: Mapped[int] = mapped_column(
        Integer, nullable=False, server_default=text("0")
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


def _catalog_translation_table(
    table_name: str,
    parent_table_name: str,
    parent_id_column: str,
) -> Table:
    return Table(
        table_name,
        Base.metadata,
        Column(
            parent_id_column,
            BigInteger,
            ForeignKey(f"{parent_table_name}.id", ondelete="CASCADE"),
            nullable=False,
        ),
        Column("locale", Text, nullable=False),
        Column("name", Text, nullable=False),
        Column("description", Text),
        PrimaryKeyConstraint(
            parent_id_column,
            "locale",
            name=f"{table_name}_pkey",
        ),
        CheckConstraint(
            "locale ~ '^[a-z]{2}(-[A-Za-z0-9]{2,8})*$'",
            name=f"{table_name}_locale_format_check",
        ),
        CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name=f"{table_name}_name_length_check",
        ),
        CheckConstraint(
            "description is null or char_length(description) <= 500",
            name=f"{table_name}_description_length_check",
        ),
        Index(f"{table_name}_locale_idx", "locale"),
    )


interest_translations = _catalog_translation_table(
    "interest_translations",
    "interests",
    "interest_id",
)
meal_price_preference_translations = _catalog_translation_table(
    "meal_price_preference_translations",
    "meal_price_preferences",
    "meal_price_preference_id",
)
dietary_preference_translations = _catalog_translation_table(
    "dietary_preference_translations",
    "dietary_preferences",
    "dietary_preference_id",
)
food_restriction_translations = _catalog_translation_table(
    "food_restriction_translations",
    "food_restrictions",
    "food_restriction_id",
)
language_translations = _catalog_translation_table(
    "language_translations",
    "languages",
    "language_id",
)
social_preference_translations = _catalog_translation_table(
    "social_preference_translations",
    "social_preferences",
    "social_preference_id",
)


user_interests = Table(
    "user_interests",
    Base.metadata,
    Column(
        "user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "interest_id",
        BigInteger,
        ForeignKey("interests.id", ondelete="RESTRICT"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    Index("user_interests_interest_id_idx", "interest_id"),
)


user_food_restrictions = Table(
    "user_food_restrictions",
    Base.metadata,
    Column(
        "user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "food_restriction_id",
        BigInteger,
        ForeignKey("food_restrictions.id", ondelete="RESTRICT"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    Index(
        "user_food_restrictions_food_restriction_id_idx",
        "food_restriction_id",
    ),
)


user_languages = Table(
    "user_languages",
    Base.metadata,
    Column(
        "user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "language_id",
        BigInteger,
        ForeignKey("languages.id", ondelete="RESTRICT"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    Index("user_languages_language_id_idx", "language_id"),
)


user_friendships = Table(
    "user_friendships",
    Base.metadata,
    Column(
        "user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "friend_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    CheckConstraint(
        "user_id < friend_user_id",
        name="user_friendships_canonical_pair_check",
    ),
    Index("user_friendships_friend_user_id_idx", "friend_user_id"),
)


user_blocks = Table(
    "user_blocks",
    Base.metadata,
    Column(
        "blocker_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "blocked_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    CheckConstraint(
        "blocker_user_id <> blocked_user_id",
        name="user_blocks_distinct_users_check",
    ),
    Index("user_blocks_blocked_user_id_idx", "blocked_user_id"),
)


user_reports = Table(
    "user_reports",
    Base.metadata,
    Column(
        "reporter_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "reported_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    Column("category", Text, nullable=False, server_default=text("'other'")),
    Column("details", Text),
    Column("status", Text, nullable=False, server_default=text("'submitted'")),
    Column("reviewed_at", DateTime(timezone=True)),
    Column("resolution_note", Text),
    Column(
        "updated_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    CheckConstraint(
        "reporter_user_id <> reported_user_id",
        name="user_reports_distinct_users_check",
    ),
    CheckConstraint(
        "category in ('inappropriate', 'harassment', 'scam', 'other')",
        name="user_reports_category_check",
    ),
    CheckConstraint(
        "status in ('submitted', 'under_review', 'resolved', 'dismissed')",
        name="user_reports_status_check",
    ),
    CheckConstraint(
        "details is null or char_length(details) <= 2000",
        name="user_reports_details_length_check",
    ),
    CheckConstraint(
        "resolution_note is null or char_length(resolution_note) <= 2000",
        name="user_reports_resolution_note_length_check",
    ),
    Index("user_reports_reported_user_id_idx", "reported_user_id"),
    Index("user_reports_status_created_at_idx", "status", "created_at"),
)


user_friend_requests = Table(
    "user_friend_requests",
    Base.metadata,
    Column(
        "requester_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "recipient_user_id",
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    ),
    Column(
        "created_at",
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    ),
    CheckConstraint(
        "requester_user_id <> recipient_user_id",
        name="user_friend_requests_distinct_users_check",
    ),
    Index(
        "user_friend_requests_recipient_created_idx",
        "recipient_user_id",
        "created_at",
    ),
)

Index(
    "user_friend_requests_pair_key",
    func.least(
        user_friend_requests.c.requester_user_id,
        user_friend_requests.c.recipient_user_id,
    ),
    func.greatest(
        user_friend_requests.c.requester_user_id,
        user_friend_requests.c.recipient_user_id,
    ),
    unique=True,
)


class AuthSession(Base):
    __tablename__ = "auth_sessions"
    __table_args__ = (
        UniqueConstraint("user_id", name="auth_sessions_user_id_key"),
        UniqueConstraint("token_hash", name="auth_sessions_token_hash_key"),
    )

    id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
    )
    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    token_hash: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )

    user: Mapped[User] = relationship(back_populates="sessions")
