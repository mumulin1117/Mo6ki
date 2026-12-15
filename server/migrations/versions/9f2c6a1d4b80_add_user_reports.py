"""Add direct user reports.

Revision ID: 9f2c6a1d4b80
Revises: c4e8a1b7d206
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "9f2c6a1d4b80"
down_revision: str | None = "c4e8a1b7d206"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "user_reports",
        sa.Column("reporter_user_id", sa.BigInteger(), nullable=False),
        sa.Column("reported_user_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "reporter_user_id <> reported_user_id",
            name="user_reports_distinct_users_check",
        ),
        sa.ForeignKeyConstraint(
            ["reporter_user_id"], ["users.id"], ondelete="CASCADE"
        ),
        sa.ForeignKeyConstraint(
            ["reported_user_id"], ["users.id"], ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint(
            "reporter_user_id", "reported_user_id", name="user_reports_pkey"
        ),
    )
    op.create_index(
        "user_reports_reported_user_id_idx",
        "user_reports",
        ["reported_user_id"],
    )


def downgrade() -> None:
    op.drop_index("user_reports_reported_user_id_idx", table_name="user_reports")
    op.drop_table("user_reports")
