"""Add directional user friend requests.

Revision ID: f3a7c2d9e614
Revises: a6c9e2f4b817
Create Date: 2026-11-05
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "f3a7c2d9e614"
down_revision: str | None = "a6c9e2f4b817"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "user_friend_requests",
        sa.Column("requester_user_id", sa.BigInteger(), nullable=False),
        sa.Column("recipient_user_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "requester_user_id <> recipient_user_id",
            name="user_friend_requests_distinct_users_check",
        ),
        sa.ForeignKeyConstraint(
            ["requester_user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["recipient_user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint(
            "requester_user_id",
            "recipient_user_id",
            name="user_friend_requests_pkey",
        ),
    )
    op.create_index(
        "user_friend_requests_recipient_created_idx",
        "user_friend_requests",
        ["recipient_user_id", "created_at"],
    )
    op.execute(
        """
        create unique index user_friend_requests_pair_key
        on user_friend_requests (
            least(requester_user_id, recipient_user_id),
            greatest(requester_user_id, recipient_user_id)
        )
        """
    )


def downgrade() -> None:
    op.drop_index(
        "user_friend_requests_pair_key",
        table_name="user_friend_requests",
    )
    op.drop_index(
        "user_friend_requests_recipient_created_idx",
        table_name="user_friend_requests",
    )
    op.drop_table("user_friend_requests")
