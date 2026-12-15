"""Simplify authentication sessions and remove email challenges.

Revision ID: 5d8207272236
Revises: a5475370f06a
Create Date: 2026-10-23
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql


revision: str = "5d8207272236"
down_revision: str | None = "a5475370f06a"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_table("email_auth_challenges")

    op.drop_index("auth_sessions_active_user_idx", table_name="auth_sessions")
    op.drop_constraint(
        "auth_sessions_expiry_check",
        "auth_sessions",
        type_="check",
    )
    op.drop_constraint(
        "auth_sessions_refresh_token_hash_key",
        "auth_sessions",
        type_="unique",
    )
    op.alter_column(
        "auth_sessions",
        "refresh_token_hash",
        new_column_name="token_hash",
    )
    op.drop_column("auth_sessions", "user_agent")
    op.drop_column("auth_sessions", "ip_address")
    op.drop_column("auth_sessions", "expires_at")
    op.drop_column("auth_sessions", "revoked_at")
    op.drop_column("auth_sessions", "last_used_at")
    # The new model allows only one token per user. Keep the newest existing
    # session so databases that already contain login data can migrate cleanly.
    op.execute(
        """
        delete from auth_sessions
        where id in (
            select id
            from (
                select
                    id,
                    row_number() over (
                        partition by user_id
                        order by created_at desc, id desc
                    ) as position
                from auth_sessions
            ) ranked_sessions
            where position > 1
        )
        """
    )
    op.create_unique_constraint(
        "auth_sessions_user_id_key",
        "auth_sessions",
        ["user_id"],
    )
    op.create_unique_constraint(
        "auth_sessions_token_hash_key",
        "auth_sessions",
        ["token_hash"],
    )


def downgrade() -> None:
    op.drop_constraint(
        "auth_sessions_token_hash_key",
        "auth_sessions",
        type_="unique",
    )
    op.drop_constraint(
        "auth_sessions_user_id_key",
        "auth_sessions",
        type_="unique",
    )
    op.add_column(
        "auth_sessions",
        sa.Column("last_used_at", sa.DateTime(timezone=True)),
    )
    op.add_column(
        "auth_sessions",
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
    )
    op.add_column(
        "auth_sessions",
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column("auth_sessions", sa.Column("ip_address", postgresql.INET()))
    op.add_column("auth_sessions", sa.Column("user_agent", sa.Text()))
    op.execute(
        "update auth_sessions "
        "set expires_at = created_at + interval '30 days' "
        "where expires_at is null"
    )
    op.alter_column("auth_sessions", "expires_at", nullable=False)
    op.alter_column(
        "auth_sessions",
        "token_hash",
        new_column_name="refresh_token_hash",
    )
    op.create_unique_constraint(
        "auth_sessions_refresh_token_hash_key",
        "auth_sessions",
        ["refresh_token_hash"],
    )
    op.create_check_constraint(
        "auth_sessions_expiry_check",
        "auth_sessions",
        "expires_at > created_at",
    )
    op.create_index(
        "auth_sessions_active_user_idx",
        "auth_sessions",
        ["user_id", sa.text("expires_at desc")],
        postgresql_where=sa.text("revoked_at is null"),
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
