from datetime import datetime
from uuid import UUID

from sqlalchemy import BigInteger, CheckConstraint, DateTime, ForeignKey, Index, LargeBinary, Text, UniqueConstraint, func, text
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Conversation(Base):
    __tablename__ = "conversations"
    __table_args__ = (
        CheckConstraint("kind in ('direct')", name="conversations_kind_check"),
        CheckConstraint(
            "last_message_seq >= 0",
            name="conversations_last_message_seq_check",
        ),
        Index("conversations_updated_at_idx", "updated_at"),
    )

    id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
    )
    kind: Mapped[str] = mapped_column(Text, nullable=False, server_default=text("'direct'"))
    last_message_seq: Mapped[int] = mapped_column(
        BigInteger,
        nullable=False,
        server_default=text("0"),
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class ConversationMember(Base):
    __tablename__ = "conversation_members"
    __table_args__ = (
        CheckConstraint(
            "last_read_seq >= 0",
            name="conversation_members_last_read_seq_check",
        ),
        Index("conversation_members_user_id_idx", "user_id", "conversation_id"),
    )

    conversation_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("conversations.id", ondelete="CASCADE"),
        primary_key=True,
    )
    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    )
    last_read_seq: Mapped[int] = mapped_column(
        BigInteger,
        nullable=False,
        server_default=text("0"),
    )
    joined_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class ChatMessage(Base):
    __tablename__ = "chat_messages"
    __table_args__ = (
        CheckConstraint("seq > 0", name="chat_messages_seq_check"),
        CheckConstraint(
            "type in ('text', 'gift', 'image')",
            name="chat_messages_type_check",
        ),
        CheckConstraint(
            "(type = 'image' AND image_jpeg IS NOT NULL AND octet_length(image_jpeg) BETWEEN 4 AND 5242880)"
            " OR (type <> 'image' AND image_jpeg IS NULL)",
            name="chat_messages_image_check",
        ),
        CheckConstraint(
            "char_length(body) between 1 and 2000",
            name="chat_messages_body_length_check",
        ),
        UniqueConstraint(
            "conversation_id",
            "seq",
            name="chat_messages_conversation_seq_key",
        ),
        UniqueConstraint(
            "sender_id",
            "client_message_id",
            name="chat_messages_sender_client_message_key",
        ),
        Index(
            "chat_messages_conversation_id_seq_idx",
            "conversation_id",
            "seq",
        ),
        Index("chat_messages_sender_id_idx", "sender_id"),
    )

    id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
    )
    conversation_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("conversations.id", ondelete="CASCADE"),
        nullable=False,
    )
    sender_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    client_message_id: Mapped[UUID] = mapped_column(PG_UUID(as_uuid=True), nullable=False)
    seq: Mapped[int] = mapped_column(BigInteger, nullable=False)
    type: Mapped[str] = mapped_column(Text, nullable=False, server_default=text("'text'"))
    body: Mapped[str] = mapped_column(Text, nullable=False)
    # 会话列表、聊天历史和推送均只传元数据，查看图片时单独鉴权读取。
    image_jpeg: Mapped[bytes | None] = mapped_column(LargeBinary, deferred=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    edited_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
