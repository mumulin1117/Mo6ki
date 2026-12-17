"""私聊照片随消息一同管理，不生成可公开访问的图片链接。"""

from alembic import op
import sqlalchemy as sa


revision = "d4268a3c512f"
down_revision = "b21e9a07c456"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("chat_messages", sa.Column("image_jpeg", sa.LargeBinary()))
    op.drop_constraint("chat_messages_type_check", "chat_messages", type_="check")
    op.create_check_constraint(
        "chat_messages_type_check", "chat_messages", "type in ('text', 'gift', 'image')"
    )
    op.create_check_constraint(
        "chat_messages_image_check", "chat_messages",
        "(type = 'image' AND image_jpeg IS NOT NULL AND octet_length(image_jpeg) BETWEEN 4 AND 5242880)"
        " OR (type <> 'image' AND image_jpeg IS NULL)",
    )


def downgrade() -> None:
    # 回退前先保存照片，避免自动删除已有私聊数据。
    if op.get_bind().scalar(sa.text("SELECT EXISTS (SELECT 1 FROM chat_messages WHERE type = 'image')")):
        raise RuntimeError("已有图片消息，须先完成数据迁移再回退。")
    op.drop_constraint("chat_messages_image_check", "chat_messages", type_="check")
    op.drop_constraint("chat_messages_type_check", "chat_messages", type_="check")
    op.create_check_constraint(
        "chat_messages_type_check", "chat_messages", "type in ('text', 'gift')"
    )
    op.drop_column("chat_messages", "image_jpeg")
