"""Add account deletion timestamp and plan moderation reports.

Revision ID: 6a1f4d8c2b90
Revises: 3b7e1c9a5d20
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "6a1f4d8c2b90"
down_revision: str | None = "3b7e1c9a5d20"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_table(
        "plan_reports",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            nullable=False,
        ),
        sa.Column("plan_id", sa.BigInteger(), nullable=False),
        sa.Column("reporter_user_id", sa.BigInteger(), nullable=False),
        sa.Column("category", sa.Text(), nullable=False),
        sa.Column("details", sa.Text(), nullable=True),
        sa.Column(
            "status",
            sa.Text(),
            server_default="submitted",
            nullable=False,
        ),
        sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("resolution_note", sa.Text(), nullable=True),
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
            "category in ('inappropriate', 'harassment', 'scam', 'other')",
            name="plan_reports_category_check",
        ),
        sa.CheckConstraint(
            "status in ('submitted', 'under_review', 'resolved', 'dismissed')",
            name="plan_reports_status_check",
        ),
        sa.CheckConstraint(
            "details is null or char_length(details) <= 2000",
            name="plan_reports_details_length_check",
        ),
        sa.CheckConstraint(
            "resolution_note is null or char_length(resolution_note) <= 2000",
            name="plan_reports_resolution_note_length_check",
        ),
        sa.ForeignKeyConstraint(
            ["plan_id"],
            ["plans.id"],
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["reporter_user_id"],
            ["users.id"],
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="plan_reports_pkey"),
        sa.UniqueConstraint(
            "plan_id",
            "reporter_user_id",
            name="plan_reports_plan_id_reporter_user_id_key",
        ),
    )
    op.create_index(
        "plan_reports_reporter_user_id_idx",
        "plan_reports",
        ["reporter_user_id"],
    )
    op.create_index(
        "plan_reports_plan_id_idx",
        "plan_reports",
        ["plan_id"],
    )
    op.create_index(
        "plan_reports_status_created_at_idx",
        "plan_reports",
        ["status", "created_at"],
    )


def downgrade() -> None:
    op.drop_index(
        "plan_reports_status_created_at_idx",
        table_name="plan_reports",
    )
    op.drop_index("plan_reports_plan_id_idx", table_name="plan_reports")
    op.drop_index(
        "plan_reports_reporter_user_id_idx",
        table_name="plan_reports",
    )
    op.drop_table("plan_reports")
    op.drop_column("users", "deleted_at")
