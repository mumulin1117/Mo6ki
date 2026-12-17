"""将用户上传的饭局封面与原有外链封面分开存储。"""

from alembic import op
import sqlalchemy as sa


revision = "3290bd8461f1"
down_revision = "f08ec71cd592"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("plans", sa.Column("cover_jpeg", sa.LargeBinary()))
    op.create_check_constraint(
        "plans_uploaded_cover_check", "plans",
        "cover_jpeg IS NULL OR (cover_image_url IS NULL AND octet_length(cover_jpeg) BETWEEN 4 AND 1572864)",
    )


def downgrade() -> None:
    if op.get_bind().scalar(sa.text("SELECT EXISTS (SELECT 1 FROM plans WHERE cover_jpeg IS NOT NULL)")):
        raise RuntimeError("已有饭局封面，须先完成数据迁移再回退。")
    op.drop_constraint("plans_uploaded_cover_check", "plans", type_="check")
    op.drop_column("plans", "cover_jpeg")
