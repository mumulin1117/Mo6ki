"""记录用户首次确认社区规则的版本和时间，历史账号不补写确认记录。"""

from alembic import op
import sqlalchemy as sa


revision = "b21e9a07c456"
down_revision = "8c3f5e0b2d74"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("profiles", sa.Column("community_rules_version", sa.Text()))
    op.add_column("profiles", sa.Column("community_rules_accepted_at", sa.DateTime(timezone=True)))


def downgrade() -> None:
    op.drop_column("profiles", "community_rules_accepted_at")
    op.drop_column("profiles", "community_rules_version")
