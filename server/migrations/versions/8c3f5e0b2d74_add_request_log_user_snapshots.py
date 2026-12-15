"""Add request-time user snapshots to API logs.

Revision ID: 8c3f5e0b2d74
Revises: 7b2e4d9a1c63
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "8c3f5e0b2d74"
down_revision: str | None = "7b2e4d9a1c63"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "api_request_logs",
        sa.Column(
            "user_email_snapshot",
            sa.Text(),
            nullable=True,
            comment="Request-time email snapshot retained for API audit display.",
        ),
    )
    op.add_column(
        "api_request_logs",
        sa.Column(
            "user_nickname_snapshot",
            sa.Text(),
            nullable=True,
            comment="Request-time profile name snapshot retained for API audit display.",
        ),
    )
    op.execute(
        """
        update api_request_logs as logs
        set
            user_email_snapshot = users.email::text,
            user_nickname_snapshot = profiles.name
        from users
        left join profiles on profiles.user_id = users.id
        where logs.user_id = users.id
          and (
              logs.user_email_snapshot is null
              or logs.user_nickname_snapshot is null
          )
        """
    )


def downgrade() -> None:
    op.drop_column("api_request_logs", "user_nickname_snapshot")
    op.drop_column("api_request_logs", "user_email_snapshot")
