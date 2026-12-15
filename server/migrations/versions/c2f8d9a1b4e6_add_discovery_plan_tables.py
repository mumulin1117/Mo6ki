"""Add discovery plan tables.

Revision ID: c2f8d9a1b4e6
Revises: 7a3d1f24c9e8
Create Date: 2026-10-26
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql


revision: str = "c2f8d9a1b4e6"
down_revision: str | None = "7a3d1f24c9e8"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "venues",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
        ),
        sa.Column("provider", sa.Text(), nullable=False),
        sa.Column("provider_place_id", sa.Text(), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("city_code", sa.Text(), nullable=False),
        sa.Column("area_name", sa.Text()),
        sa.Column("address", sa.Text()),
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
        sa.UniqueConstraint(
            "provider",
            "provider_place_id",
            name="venues_provider_place_key",
        ),
        sa.CheckConstraint(
            "char_length(btrim(provider)) between 1 and 50",
            name="venues_provider_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(provider_place_id)) between 1 and 255",
            name="venues_provider_place_id_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(name)) between 1 and 120",
            name="venues_name_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(city_code)) between 1 and 50",
            name="venues_city_code_length_check",
        ),
        sa.CheckConstraint(
            "area_name is null or "
            "char_length(btrim(area_name)) between 1 and 100",
            name="venues_area_name_length_check",
        ),
        sa.CheckConstraint(
            "address is null or char_length(btrim(address)) between 1 and 300",
            name="venues_address_length_check",
        ),
    )
    op.create_index("venues_city_code_idx", "venues", ["city_code"])

    op.create_table(
        "plans",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
        ),
        sa.Column(
            "public_id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
            comment="Opaque plan identifier returned by the public API.",
        ),
        sa.Column("venue_id", sa.BigInteger(), nullable=False),
        sa.Column("kind", sa.Text(), nullable=False),
        sa.Column("title", sa.Text(), nullable=False),
        sa.Column("description", sa.Text()),
        sa.Column("cover_image_url", sa.Text()),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True)),
        sa.Column("capacity", sa.Integer(), nullable=False),
        sa.Column(
            "join_policy",
            sa.Text(),
            server_default=sa.text("'approval'"),
            nullable=False,
        ),
        sa.Column(
            "status",
            sa.Text(),
            server_default=sa.text("'draft'"),
            nullable=False,
        ),
        sa.Column("estimated_price_min", sa.Numeric(10, 2)),
        sa.Column("estimated_price_max", sa.Numeric(10, 2)),
        sa.Column("currency_code", sa.Text()),
        sa.Column(
            "version",
            sa.Integer(),
            server_default=sa.text("1"),
            nullable=False,
        ),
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
        sa.ForeignKeyConstraint(
            ["venue_id"],
            ["venues.id"],
            name="plans_venue_id_fkey",
            ondelete="RESTRICT",
        ),
        sa.UniqueConstraint("public_id", name="plans_public_id_key"),
        sa.CheckConstraint(
            "kind = lower(btrim(kind)) and "
            "kind ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name="plans_kind_format_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(title)) between 1 and 120",
            name="plans_title_length_check",
        ),
        sa.CheckConstraint(
            "description is null or char_length(description) <= 2000",
            name="plans_description_length_check",
        ),
        sa.CheckConstraint(
            "cover_image_url is null or "
            "(char_length(cover_image_url) <= 2048 and "
            "cover_image_url ~ '^https?://[^[:space:]]+$')",
            name="plans_cover_image_url_format_check",
        ),
        sa.CheckConstraint(
            "ends_at is null or ends_at > starts_at",
            name="plans_time_range_check",
        ),
        sa.CheckConstraint("capacity >= 2", name="plans_capacity_check"),
        sa.CheckConstraint(
            "join_policy in ('approval', 'automatic')",
            name="plans_join_policy_check",
        ),
        sa.CheckConstraint(
            "status in "
            "('draft', 'open', 'in_progress', 'completed', "
            "'cancelled', 'suspended')",
            name="plans_status_check",
        ),
        sa.CheckConstraint(
            "(estimated_price_min is null and estimated_price_max is null "
            "and currency_code is null) or "
            "(estimated_price_min is not null and "
            "estimated_price_max is not null and currency_code is not null)",
            name="plans_price_completeness_check",
        ),
        sa.CheckConstraint(
            "estimated_price_min is null or estimated_price_min >= 0",
            name="plans_price_min_check",
        ),
        sa.CheckConstraint(
            "estimated_price_max is null or "
            "estimated_price_max >= estimated_price_min",
            name="plans_price_range_check",
        ),
        sa.CheckConstraint(
            "currency_code is null or currency_code ~ '^[A-Z]{3}$'",
            name="plans_currency_code_format_check",
        ),
        sa.CheckConstraint("version >= 1", name="plans_version_check"),
    )
    op.create_index("plans_venue_id_idx", "plans", ["venue_id"])
    op.create_index(
        "plans_open_starts_at_id_idx",
        "plans",
        ["starts_at", "id"],
        postgresql_where=sa.text("status = 'open'"),
    )
    op.create_index(
        "plans_open_kind_starts_at_id_idx",
        "plans",
        ["kind", "starts_at", "id"],
        postgresql_where=sa.text("status = 'open'"),
    )

    op.create_table(
        "plan_memberships",
        sa.Column("plan_id", sa.BigInteger(), nullable=False),
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("role", sa.Text(), nullable=False),
        sa.Column("status", sa.Text(), nullable=False),
        sa.Column("message", sa.Text()),
        sa.Column("decided_at", sa.DateTime(timezone=True)),
        sa.Column("activated_at", sa.DateTime(timezone=True)),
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
        sa.ForeignKeyConstraint(
            ["plan_id"],
            ["plans.id"],
            name="plan_memberships_plan_id_fkey",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="plan_memberships_user_id_fkey",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint(
            "plan_id",
            "user_id",
            name="plan_memberships_pkey",
        ),
        sa.CheckConstraint(
            "role in ('host', 'participant')",
            name="plan_memberships_role_check",
        ),
        sa.CheckConstraint(
            "status in ('pending', 'active', 'rejected', 'left', 'removed')",
            name="plan_memberships_status_check",
        ),
        sa.CheckConstraint(
            "role <> 'host' or status = 'active'",
            name="plan_memberships_host_active_check",
        ),
        sa.CheckConstraint(
            "message is null or char_length(message) <= 500",
            name="plan_memberships_message_length_check",
        ),
    )
    op.create_index(
        "plan_memberships_one_host_per_plan_key",
        "plan_memberships",
        ["plan_id"],
        unique=True,
        postgresql_where=sa.text("role = 'host'"),
    )
    op.create_index(
        "plan_memberships_user_status_plan_idx",
        "plan_memberships",
        ["user_id", "status", "plan_id"],
    )
    op.create_index(
        "plan_memberships_plan_status_idx",
        "plan_memberships",
        ["plan_id", "status"],
    )

    op.create_table(
        "plan_interests",
        sa.Column("plan_id", sa.BigInteger(), nullable=False),
        sa.Column("interest_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["plan_id"],
            ["plans.id"],
            name="plan_interests_plan_id_fkey",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["interest_id"],
            ["interests.id"],
            name="plan_interests_interest_id_fkey",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint(
            "plan_id",
            "interest_id",
            name="plan_interests_pkey",
        ),
    )
    op.create_index(
        "plan_interests_interest_id_idx",
        "plan_interests",
        ["interest_id"],
    )

    for table_name in ("venues", "plans", "plan_memberships"):
        op.execute(
            f"create trigger {table_name}_set_updated_at "
            f"before update on {table_name} "
            "for each row execute function set_updated_at()"
        )


def downgrade() -> None:
    op.drop_index(
        "plan_interests_interest_id_idx",
        table_name="plan_interests",
    )
    op.drop_table("plan_interests")

    op.drop_index(
        "plan_memberships_plan_status_idx",
        table_name="plan_memberships",
    )
    op.drop_index(
        "plan_memberships_user_status_plan_idx",
        table_name="plan_memberships",
    )
    op.drop_index(
        "plan_memberships_one_host_per_plan_key",
        table_name="plan_memberships",
    )
    op.drop_table("plan_memberships")

    op.drop_index(
        "plans_open_kind_starts_at_id_idx",
        table_name="plans",
    )
    op.drop_index("plans_open_starts_at_id_idx", table_name="plans")
    op.drop_index("plans_venue_id_idx", table_name="plans")
    op.drop_table("plans")

    op.drop_index("venues_city_code_idx", table_name="venues")
    op.drop_table("venues")
