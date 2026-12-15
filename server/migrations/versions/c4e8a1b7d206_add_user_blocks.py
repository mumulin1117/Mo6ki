"""Add directional user blocks.

Revision ID: c4e8a1b7d206
Revises: f3a7c2d9e614
Create Date: 2026-11-05
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "c4e8a1b7d206"
down_revision: str | None = "f3a7c2d9e614"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "user_blocks",
        sa.Column("blocker_user_id", sa.BigInteger(), nullable=False),
        sa.Column("blocked_user_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "blocker_user_id <> blocked_user_id",
            name="user_blocks_distinct_users_check",
        ),
        sa.ForeignKeyConstraint(
            ["blocker_user_id"], ["users.id"], ondelete="CASCADE"
        ),
        sa.ForeignKeyConstraint(
            ["blocked_user_id"], ["users.id"], ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint(
            "blocker_user_id", "blocked_user_id", name="user_blocks_pkey"
        ),
    )
    op.create_index(
        "user_blocks_blocked_user_id_idx",
        "user_blocks",
        ["blocked_user_id"],
    )


def downgrade() -> None:
    op.drop_index("user_blocks_blocked_user_id_idx", table_name="user_blocks")
    op.drop_table("user_blocks")
