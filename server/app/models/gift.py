from datetime import datetime
from uuid import UUID

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Gift(Base):
    __tablename__ = "gifts"
    __table_args__ = (
        UniqueConstraint("code", name="gifts_code_key"),
        CheckConstraint(
            "code = lower(btrim(code)) and code ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name="gifts_code_format_check",
        ),
        CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name="gifts_name_length_check",
        ),
        CheckConstraint("price_coins > 0", name="gifts_price_coins_check"),
        CheckConstraint("sort_order >= 0", name="gifts_sort_order_check"),
        CheckConstraint(
            "char_length(image_path) between 1 and 100 and "
            "image_path ~ '^[a-z0-9][a-z0-9_-]{0,49}\\.png$'",
            name="gifts_image_path_format_check",
        ),
        Index("gifts_active_sort_order_idx", "is_active", "sort_order"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    code: Mapped[str] = mapped_column(Text, nullable=False)
    name: Mapped[str] = mapped_column(Text, nullable=False)
    price_coins: Mapped[int] = mapped_column(BigInteger, nullable=False)
    image_path: Mapped[str] = mapped_column(Text, nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, nullable=False)
    is_active: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("true"),
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class UserCoinAccount(Base):
    __tablename__ = "user_coin_accounts"
    __table_args__ = (
        CheckConstraint(
            "balance_coins >= 0",
            name="user_coin_accounts_balance_coins_check",
        ),
    )

    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    )
    balance_coins: Mapped[int] = mapped_column(
        BigInteger,
        nullable=False,
        server_default=text("40"),
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class CoinPurchaseProduct(Base):
    __tablename__ = "coin_purchase_products"
    __table_args__ = (
        CheckConstraint(
            "char_length(btrim(product_id)) between 1 and 100",
            name="coin_purchase_products_product_id_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(title)) between 1 and 100",
            name="coin_purchase_products_title_length_check",
        ),
        CheckConstraint(
            "amount_coins > 0",
            name="coin_purchase_products_amount_coins_check",
        ),
        CheckConstraint(
            "char_length(btrim(price_display)) between 1 and 50",
            name="coin_purchase_products_price_display_length_check",
        ),
        CheckConstraint(
            "sort_order >= 0",
            name="coin_purchase_products_sort_order_check",
        ),
        Index(
            "coin_purchase_products_visible_sort_order_idx",
            "is_visible",
            "sort_order",
        ),
    )

    product_id: Mapped[str] = mapped_column(Text, primary_key=True)
    title: Mapped[str] = mapped_column(Text, nullable=False)
    amount_coins: Mapped[int] = mapped_column(BigInteger, nullable=False)
    price_display: Mapped[str] = mapped_column(Text, nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, nullable=False)
    is_visible: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("true"),
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class CoinPurchase(Base):
    __tablename__ = "coin_purchases"
    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "order_id",
            name="coin_purchases_user_id_order_id_key",
        ),
        UniqueConstraint(
            "apple_transaction_id",
            name="coin_purchases_apple_transaction_id_key",
        ),
        CheckConstraint(
            "amount_coins > 0",
            name="coin_purchases_amount_coins_check",
        ),
        CheckConstraint(
            "balance_after >= 0",
            name="coin_purchases_balance_after_check",
        ),
        CheckConstraint(
            "status in ('pending', 'completed')",
            name="coin_purchases_status_check",
        ),
        CheckConstraint(
            "(status = 'pending' and apple_transaction_id is null and receipt_data is null and "
            "balance_after is null and completed_at is null) or "
            "(status = 'completed' and balance_after is not null and "
            "completed_at is not null and "
            "((apple_transaction_id is null and receipt_data is null) or "
            "(length(btrim(apple_transaction_id)) > 0 and "
            "length(btrim(receipt_data)) > 0)))",
            name="coin_purchases_state_fields_check",
        ),
        Index(
            "coin_purchases_user_id_created_at_id_idx",
            "user_id",
            "created_at",
            "id",
        ),
        Index(
            "coin_purchases_user_id_status_created_at_idx",
            "user_id",
            "status",
            "created_at",
        ),
        Index("coin_purchases_product_id_idx", "product_id"),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    user_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    order_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        nullable=False,
    )
    status: Mapped[str] = mapped_column(Text, nullable=False, default="pending")
    product_id: Mapped[str] = mapped_column(
        Text,
        ForeignKey("coin_purchase_products.product_id", ondelete="RESTRICT"),
        nullable=False,
    )
    apple_transaction_id: Mapped[str | None] = mapped_column(Text)
    receipt_data: Mapped[str | None] = mapped_column(Text)
    amount_coins: Mapped[int] = mapped_column(BigInteger, nullable=False)
    balance_after: Mapped[int | None] = mapped_column(BigInteger)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class GiftSend(Base):
    __tablename__ = "gift_sends"
    __table_args__ = (
        UniqueConstraint("chat_message_id", name="gift_sends_chat_message_id_key"),
        CheckConstraint("cost_coins > 0", name="gift_sends_cost_coins_check"),
        CheckConstraint(
            "balance_after >= 0",
            name="gift_sends_balance_after_check",
        ),
        Index("gift_sends_sender_id_created_at_idx", "sender_id", "created_at"),
        Index(
            "gift_sends_recipient_id_created_at_idx",
            "recipient_id",
            "created_at",
        ),
        Index("gift_sends_gift_id_idx", "gift_id"),
    )

    id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        primary_key=True,
        server_default=text("gen_random_uuid()"),
    )
    sender_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    recipient_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    gift_id: Mapped[int] = mapped_column(
        BigInteger,
        ForeignKey("gifts.id", ondelete="RESTRICT"),
        nullable=False,
    )
    chat_message_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("chat_messages.id", ondelete="CASCADE"),
        nullable=False,
    )
    cost_coins: Mapped[int] = mapped_column(
        BigInteger,
        nullable=False,
        comment="Immutable snapshot of the gift price at send time.",
    )
    balance_after: Mapped[int] = mapped_column(BigInteger, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
