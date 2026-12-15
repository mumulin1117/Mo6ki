"""Add invitation-only plan access mode.

Revision ID: a6c9e2f4b817
Revises: e2f5b8c0d413
"""

from alembic import op


revision: str = "a6c9e2f4b817"
down_revision: str | None = "e2f5b8c0d413"
branch_labels: str | None = None
depends_on: str | None = None


def upgrade() -> None:
    op.drop_constraint("plans_join_policy_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_join_policy_check",
        "plans",
        "join_policy in ('automatic', 'invite_only')",
    )


def downgrade() -> None:
    op.execute("update plans set join_policy = 'automatic' where join_policy = 'invite_only'")
    op.drop_constraint("plans_join_policy_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_join_policy_check",
        "plans",
        "join_policy = 'automatic'",
    )
