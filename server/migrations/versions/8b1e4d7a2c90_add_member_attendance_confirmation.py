"""Add member attendance confirmation and automatic joining.

Revision ID: 8b1e4d7a2c90
Revises: f2a7c9d4e681
"""

from alembic import op
import sqlalchemy as sa


revision: str = "8b1e4d7a2c90"
down_revision: str | None = "f2a7c9d4e681"
branch_labels: str | None = None
depends_on: str | None = None


def upgrade() -> None:
    op.add_column(
        "plan_memberships",
        sa.Column(
            "attendance_confirmed_at",
            sa.DateTime(timezone=True),
            nullable=True,
        ),
    )
    op.execute("update plans set join_policy = 'automatic'")
    op.drop_constraint("plans_join_policy_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_join_policy_check",
        "plans",
        "join_policy = 'automatic'",
    )
    op.alter_column(
        "plans",
        "join_policy",
        server_default=sa.text("'automatic'"),
    )


def downgrade() -> None:
    op.alter_column(
        "plans",
        "join_policy",
        server_default=sa.text("'approval'"),
    )
    op.drop_constraint("plans_join_policy_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_join_policy_check",
        "plans",
        "join_policy in ('approval', 'automatic')",
    )
    op.drop_column("plan_memberships", "attendance_confirmed_at")
