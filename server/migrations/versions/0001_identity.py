"""Create identity, profile, and session tables.

Revision ID: 0001_identity
Revises:
Create Date: 2026-10-23
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql


revision: str = "0001_identity"
down_revision: str | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("create extension if not exists pgcrypto")
    op.execute("create extension if not exists citext")

    op.create_table(
        "users",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
            comment="Internal database user ID. Never expose through the public API.",
        ),
        sa.Column(
            "business_id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
            comment="Opaque public user identifier returned by the API.",
        ),
        sa.Column(
            "email",
            postgresql.CITEXT(),
            nullable=True,
            comment=(
                "Canonical account email. Nullable because an Apple identity may "
                "not supply it on a later authorization."
            ),
        ),
        sa.Column(
            "status",
            sa.Text(),
            server_default=sa.text("'active'"),
            nullable=False,
        ),
        sa.Column("email_verified_at", sa.DateTime(timezone=True)),
        sa.Column("last_active_at", sa.DateTime(timezone=True)),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.UniqueConstraint("business_id", name="users_business_id_key"),
        sa.UniqueConstraint("email", name="users_email_key"),
        sa.CheckConstraint(
            "status in ('active', 'restricted', 'suspended', "
            "'deletion_pending', 'deleted')",
            name="users_status_check",
        ),
        sa.CheckConstraint(
            "email is null or length(btrim(email::text)) > 0",
            name="users_email_not_blank_check",
        ),
        sa.CheckConstraint(
            "email is null or email::text = lower(btrim(email::text))",
            name="users_email_canonical_check",
        ),
    )

    op.create_table(
        "auth_identities",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
        ),
        sa.Column(
            "user_id",
            sa.BigInteger(),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("provider", sa.Text(), nullable=False),
        sa.Column(
            "provider_subject",
            sa.Text(),
            nullable=False,
            comment=(
                "Canonical email for email auth; verified Apple sub claim for "
                "Apple auth."
            ),
        ),
        sa.Column("verified_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("last_authenticated_at", sa.DateTime(timezone=True)),
        sa.UniqueConstraint(
            "provider",
            "provider_subject",
            name="auth_identities_provider_subject_key",
        ),
        sa.UniqueConstraint(
            "user_id", "provider", name="auth_identities_user_provider_key"
        ),
        sa.CheckConstraint(
            "provider in ('email', 'apple')",
            name="auth_identities_provider_check",
        ),
        sa.CheckConstraint(
            "length(btrim(provider_subject)) > 0",
            name="auth_identities_subject_not_blank_check",
        ),
        sa.CheckConstraint(
            "provider <> 'email' or "
            "provider_subject = lower(btrim(provider_subject))",
            name="auth_identities_email_subject_canonical_check",
        ),
    )

    op.create_table(
        "email_auth_challenges",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            primary_key=True,
        ),
        sa.Column("email", postgresql.CITEXT(), nullable=False),
        sa.Column(
            "code_digest",
            sa.LargeBinary(),
            nullable=False,
            comment=(
                "HMAC digest of the one-time code using a server-side secret; "
                "never store the plaintext code."
            ),
        ),
        sa.Column(
            "failed_attempts",
            sa.SmallInteger(),
            server_default=sa.text("0"),
            nullable=False,
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("consumed_at", sa.DateTime(timezone=True)),
        sa.Column("request_ip", postgresql.INET()),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "length(btrim(email::text)) > 0",
            name="email_auth_challenges_email_not_blank_check",
        ),
        sa.CheckConstraint(
            "email::text = lower(btrim(email::text))",
            name="email_auth_challenges_email_canonical_check",
        ),
        sa.CheckConstraint(
            "failed_attempts between 0 and 5",
            name="email_auth_challenges_failed_attempts_check",
        ),
        sa.CheckConstraint(
            "expires_at > created_at",
            name="email_auth_challenges_expiry_check",
        ),
        sa.CheckConstraint(
            "consumed_at is null or consumed_at >= created_at",
            name="email_auth_challenges_consumed_at_check",
        ),
    )
    op.create_index(
        "email_auth_challenges_pending_email_key",
        "email_auth_challenges",
        ["email"],
        unique=True,
        postgresql_where=sa.text("consumed_at is null"),
    )
    op.create_index(
        "email_auth_challenges_expiry_idx",
        "email_auth_challenges",
        ["expires_at"],
    )

    op.create_table(
        "profiles",
        sa.Column(
            "user_id",
            sa.BigInteger(),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("display_name", sa.Text()),
        sa.Column("bio", sa.Text()),
        sa.Column("avatar_key", sa.Text()),
        sa.Column("city_code", sa.Text()),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "display_name is null or char_length(display_name) between 1 and 50",
            name="profiles_display_name_length_check",
        ),
        sa.CheckConstraint(
            "bio is null or char_length(bio) <= 500",
            name="profiles_bio_length_check",
        ),
    )

    op.create_table(
        "auth_sessions",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            primary_key=True,
        ),
        sa.Column(
            "user_id",
            sa.BigInteger(),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("refresh_token_hash", sa.Text(), nullable=False),
        sa.Column("user_agent", sa.Text()),
        sa.Column("ip_address", postgresql.INET()),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("last_used_at", sa.DateTime(timezone=True)),
        sa.UniqueConstraint(
            "refresh_token_hash", name="auth_sessions_refresh_token_hash_key"
        ),
        sa.CheckConstraint(
            "expires_at > created_at", name="auth_sessions_expiry_check"
        ),
    )
    op.create_index(
        "auth_sessions_active_user_idx",
        "auth_sessions",
        ["user_id", sa.text("expires_at desc")],
        postgresql_where=sa.text("revoked_at is null"),
    )

    op.execute(
        """
        create or replace function set_updated_at()
        returns trigger
        language plpgsql
        as $$
        begin
            new.updated_at = now();
            return new;
        end;
        $$
        """
    )
    for table_name in ("users", "auth_identities", "profiles"):
        op.execute(
            f"create trigger {table_name}_set_updated_at "
            f"before update on {table_name} "
            "for each row execute function set_updated_at()"
        )


def downgrade() -> None:
    op.drop_index("auth_sessions_active_user_idx", table_name="auth_sessions")
    op.drop_table("auth_sessions")
    op.drop_table("profiles")
    op.drop_index(
        "email_auth_challenges_expiry_idx",
        table_name="email_auth_challenges",
    )
    op.drop_index(
        "email_auth_challenges_pending_email_key",
        table_name="email_auth_challenges",
    )
    op.drop_table("email_auth_challenges")
    op.drop_table("auth_identities")
    op.drop_table("users")
    op.execute("drop function if exists set_updated_at()")
