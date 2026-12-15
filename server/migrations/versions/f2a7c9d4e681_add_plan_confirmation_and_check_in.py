"""Add confirmed plan state and membership check-in timestamp.

Revision ID: f2a7c9d4e681
Revises: e7b4c1d9a305
"""

from alembic import op
import sqlalchemy as sa


revision: str = "f2a7c9d4e681"
down_revision: str | None = "e7b4c1d9a305"
branch_labels: str | None = None
depends_on: str | None = None


def upgrade() -> None:
    op.drop_constraint("plans_status_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_status_check",
        "plans",
        "status in ('draft', 'open', 'confirmed', 'in_progress', "
        "'completed', 'cancelled', 'suspended')",
    )
    op.add_column(
        "plan_memberships",
        sa.Column("checked_in_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column(
        "plans",
        sa.Column("restaurant_booked_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column("plans", sa.Column("host_id", sa.BigInteger(), nullable=True))
    op.execute(
        """
        update plans
        set host_id = host_membership.user_id
        from plan_memberships as host_membership
        where host_membership.plan_id = plans.id
          and host_membership.role = 'host'
        """
    )
    op.alter_column("plans", "host_id", nullable=False)
    op.create_foreign_key(
        "plans_host_id_fkey",
        "plans",
        "users",
        ["host_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_index("plans_host_id_idx", "plans", ["host_id"])
    op.drop_index("plan_memberships_one_host_per_plan_key", table_name="plan_memberships")
    op.drop_constraint(
        "plan_memberships_host_active_check",
        "plan_memberships",
        type_="check",
    )
    op.drop_constraint(
        "plan_memberships_role_check",
        "plan_memberships",
        type_="check",
    )
    op.drop_column("plan_memberships", "role")


def downgrade() -> None:
    op.add_column(
        "plan_memberships",
        sa.Column("role", sa.Text(), nullable=True),
    )
    op.execute("update plan_memberships set role = 'participant'")
    op.execute(
        """
        update plan_memberships
        set role = 'host'
        from plans
        where plans.id = plan_memberships.plan_id
          and plans.host_id = plan_memberships.user_id
        """
    )
    op.alter_column("plan_memberships", "role", nullable=False)
    op.create_check_constraint(
        "plan_memberships_role_check",
        "plan_memberships",
        "role in ('host', 'participant')",
    )
    op.create_check_constraint(
        "plan_memberships_host_active_check",
        "plan_memberships",
        "role <> 'host' or status = 'active'",
    )
    op.create_index(
        "plan_memberships_one_host_per_plan_key",
        "plan_memberships",
        ["plan_id"],
        unique=True,
        postgresql_where=sa.text("role = 'host'"),
    )
    op.drop_index("plans_host_id_idx", table_name="plans")
    op.drop_constraint("plans_host_id_fkey", "plans", type_="foreignkey")
    op.drop_column("plans", "host_id")
    op.execute("update plans set status = 'open' where status = 'confirmed'")
    op.drop_column("plans", "restaurant_booked_at")
    op.drop_column("plan_memberships", "checked_in_at")
    op.drop_constraint("plans_status_check", "plans", type_="check")
    op.create_check_constraint(
        "plans_status_check",
        "plans",
        "status in ('draft', 'open', 'in_progress', 'completed', "
        "'cancelled', 'suspended')",
    )
