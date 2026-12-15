"""Move the sequential public business ID to profiles.

Revision ID: a5475370f06a
Revises: 65610b7d08a3
Create Date: 2026-10-23 14:43:56.134685
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql


revision: str = "a5475370f06a"
down_revision: str | None = "65610b7d08a3"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint("users_business_id_key", "users", type_="unique")
    op.drop_column("users", "business_id")

    op.add_column(
        "profiles",
        sa.Column(
            "business_id",
            sa.BigInteger(),
            sa.Identity(always=True, start=60000),
            nullable=False,
            comment=(
                "Sequential public profile identifier. "
                "Never use for authorization."
            ),
        ),
    )
    op.create_unique_constraint(
        "profiles_business_id_key",
        "profiles",
        ["business_id"],
    )
    op.create_check_constraint(
        "profiles_business_id_range_check",
        "profiles",
        "business_id >= 60000",
    )


def downgrade() -> None:
    op.drop_constraint(
        "profiles_business_id_range_check",
        "profiles",
        type_="check",
    )
    op.drop_constraint(
        "profiles_business_id_key",
        "profiles",
        type_="unique",
    )
    op.drop_column("profiles", "business_id")

    op.add_column(
        "users",
        sa.Column(
            "business_id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
            comment="Opaque public user identifier returned by the API.",
        ),
    )
    op.create_unique_constraint(
        "users_business_id_key",
        "users",
        ["business_id"],
    )
