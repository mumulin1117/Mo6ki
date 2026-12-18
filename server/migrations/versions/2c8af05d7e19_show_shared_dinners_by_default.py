"""新资料默认向好友展示共同饭局明细，保留已有资料的隐私设置。"""

from alembic import op
import sqlalchemy as sa


revision = "2c8af05d7e19"
down_revision = "6b582e4f7c31"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.alter_column("profiles", "private_dinner_history", server_default=sa.false())


def downgrade() -> None:
    op.alter_column("profiles", "private_dinner_history", server_default=sa.true())
