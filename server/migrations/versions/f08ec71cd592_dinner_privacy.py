"""新旧账号默认只在好友资料页显示共同用餐次数。"""

from alembic import op
import sqlalchemy as sa


revision = "f08ec71cd592"
down_revision = "d4268a3c512f"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "profiles",
        sa.Column("private_dinner_history", sa.Boolean(), nullable=False, server_default=sa.true()),
    )


def downgrade() -> None:
    op.drop_column("profiles", "private_dinner_history")
