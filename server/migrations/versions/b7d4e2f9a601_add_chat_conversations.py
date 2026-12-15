"""Add chat conversations and messages.

Revision ID: b7d4e2f9a601
Revises: 9f2c6a1d4b80
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = "b7d4e2f9a601"
down_revision: str | None = "9f2c6a1d4b80"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "conversations",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
        ),
        sa.Column("kind", sa.Text(), server_default="direct", nullable=False),
        sa.Column("last_message_seq", sa.BigInteger(), server_default="0", nullable=False),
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
            "kind in ('direct')",
            name="conversations_kind_check",
        ),
        sa.CheckConstraint(
            "last_message_seq >= 0",
            name="conversations_last_message_seq_check",
        ),
        sa.PrimaryKeyConstraint("id", name="conversations_pkey"),
    )
    op.create_index(
        "conversations_updated_at_idx",
        "conversations",
        ["updated_at"],
    )

    op.create_table(
        "conversation_members",
        sa.Column("conversation_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("last_read_seq", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column(
            "joined_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "last_read_seq >= 0",
            name="conversation_members_last_read_seq_check",
        ),
        sa.ForeignKeyConstraint(
            ["conversation_id"],
            ["conversations.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint(
            "conversation_id",
            "user_id",
            name="conversation_members_pkey",
        ),
    )
    op.create_index(
        "conversation_members_user_id_idx",
        "conversation_members",
        ["user_id", "conversation_id"],
    )

    op.create_table(
        "chat_messages",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
        ),
        sa.Column("conversation_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("sender_id", sa.BigInteger(), nullable=False),
        sa.Column("client_message_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("seq", sa.BigInteger(), nullable=False),
        sa.Column("type", sa.Text(), server_default="text", nullable=False),
        sa.Column("body", sa.Text(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("edited_at", sa.DateTime(timezone=True)),
        sa.Column("deleted_at", sa.DateTime(timezone=True)),
        sa.CheckConstraint("seq > 0", name="chat_messages_seq_check"),
        sa.CheckConstraint("type = 'text'", name="chat_messages_type_check"),
        sa.CheckConstraint(
            "char_length(body) between 1 and 2000",
            name="chat_messages_body_length_check",
        ),
        sa.ForeignKeyConstraint(
            ["conversation_id"],
            ["conversations.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(["sender_id"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id", name="chat_messages_pkey"),
        sa.UniqueConstraint(
            "conversation_id",
            "seq",
            name="chat_messages_conversation_seq_key",
        ),
        sa.UniqueConstraint(
            "sender_id",
            "client_message_id",
            name="chat_messages_sender_client_message_key",
        ),
    )
    op.create_index(
        "chat_messages_conversation_id_seq_idx",
        "chat_messages",
        ["conversation_id", "seq"],
    )
    op.create_index(
        "chat_messages_sender_id_idx",
        "chat_messages",
        ["sender_id"],
    )


def downgrade() -> None:
    op.drop_index("chat_messages_sender_id_idx", table_name="chat_messages")
    op.drop_index(
        "chat_messages_conversation_id_seq_idx",
        table_name="chat_messages",
    )
    op.drop_table("chat_messages")
    op.drop_index(
        "conversation_members_user_id_idx",
        table_name="conversation_members",
    )
    op.drop_table("conversation_members")
    op.drop_index("conversations_updated_at_idx", table_name="conversations")
    op.drop_table("conversations")
