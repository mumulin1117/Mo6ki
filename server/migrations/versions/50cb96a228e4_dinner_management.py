"""保存饭局约定地址、个人反馈、通知偏好和客服记录。"""

from alembic import op
import sqlalchemy as sa


revision = "50cb96a228e4"
down_revision = "3290bd8461f1"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("plans", sa.Column("meeting_address", sa.String(300)))
    op.add_column("plan_memberships", sa.Column("feedback_topic", sa.String(24)))
    op.add_column("plan_memberships", sa.Column("feedback_text", sa.String(1000)))
    op.add_column("profiles", sa.Column("dinner_notifications", sa.Boolean(), nullable=False, server_default=sa.true()))
    op.create_table(
        "support_requests",
        sa.Column("id", sa.BigInteger(), sa.Identity(), primary_key=True),
        sa.Column("user_id", sa.BigInteger(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("message", sa.String(2000), nullable=False),
        sa.Column("reply", sa.String(4000)),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("replied_at", sa.DateTime(timezone=True)),
    )
    op.create_index("support_user_created_idx", "support_requests", ["user_id", "created_at"])


def downgrade() -> None:
    if op.get_bind().scalar(sa.text(
        "SELECT EXISTS (SELECT 1 FROM support_requests) OR EXISTS (SELECT 1 FROM plans "
        "WHERE meeting_address IS NOT NULL) OR EXISTS (SELECT 1 FROM plan_memberships WHERE feedback_text IS NOT NULL)"
    )):
        raise RuntimeError("请先导出客服、饭局地址和反馈记录再回退。")
    op.drop_table("support_requests")
    op.drop_column("profiles", "dinner_notifications")
    op.drop_column("plan_memberships", "feedback_text")
    op.drop_column("plan_memberships", "feedback_topic")
    op.drop_column("plans", "meeting_address")
