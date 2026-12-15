"""Track the origin of plan invitations.

Revision ID: c8a1f6d3b209
Revises: b4c7d2e9f105
Create Date: 2026-11-04
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "c8a1f6d3b209"
down_revision: str | None = "b4c7d2e9f105"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "plan_memberships",
        sa.Column("invited_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.execute(
        """
        update plan_memberships
        set invited_at = created_at
        where (
                status = 'pending'
                or decided_at > created_at
              )
          and invited_at is null
        """
    )
    op.execute(
        """
        update plan_memberships
        set status = 'rejected'
        where status = 'left'
          and invited_at is not null
        """
    )


def downgrade() -> None:
    op.drop_column("plan_memberships", "invited_at")
