"""Add user friendships and seed demo relationships.

Revision ID: d1e4a7b9c302
Revises: c8a1f6d3b209
Create Date: 2026-11-04
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "d1e4a7b9c302"
down_revision: str | None = "c8a1f6d3b209"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "user_friendships",
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("friend_user_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "user_id < friend_user_id",
            name="user_friendships_canonical_pair_check",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["friend_user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint(
            "user_id",
            "friend_user_id",
            name="user_friendships_pkey",
        ),
    )
    op.create_index(
        "user_friendships_friend_user_id_idx",
        "user_friendships",
        ["friend_user_id"],
    )
def downgrade() -> None:
    op.drop_index(
        "user_friendships_friend_user_id_idx",
        table_name="user_friendships",
    )
    op.drop_table("user_friendships")
