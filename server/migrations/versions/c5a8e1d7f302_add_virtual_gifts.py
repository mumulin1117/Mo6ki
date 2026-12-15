"""Add virtual gifts, coin accounts, and gift sends.

Revision ID: c5a8e1d7f302
Revises: b7d4e2f9a601
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = "c5a8e1d7f302"
down_revision: str | None = "b7d4e2f9a601"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    gifts = op.create_table(
        "gifts",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            nullable=False,
        ),
        sa.Column("code", sa.Text(), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("price_coins", sa.BigInteger(), nullable=False),
        sa.Column("image_path", sa.Text(), nullable=False),
        sa.Column("sort_order", sa.Integer(), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.true(), nullable=False),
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
            "code = lower(btrim(code)) and code ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name="gifts_code_format_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name="gifts_name_length_check",
        ),
        sa.CheckConstraint("price_coins > 0", name="gifts_price_coins_check"),
        sa.CheckConstraint("sort_order >= 0", name="gifts_sort_order_check"),
        sa.CheckConstraint(
            "char_length(image_path) between 1 and 100 and "
            "image_path ~ '^[a-z0-9][a-z0-9_-]{0,49}\\.png$'",
            name="gifts_image_path_format_check",
        ),
        sa.PrimaryKeyConstraint("id", name="gifts_pkey"),
        sa.UniqueConstraint("code", name="gifts_code_key"),
    )
    op.create_index(
        "gifts_active_sort_order_idx",
        "gifts",
        ["is_active", "sort_order"],
    )
    op.bulk_insert(
        gifts,
        [
            {"code": "great_pick", "name": "Great pick!", "price_coins": 20, "image_path": "great_pick.png", "sort_order": 0},
            {"code": "loved_our_chat", "name": "Loved our chat", "price_coins": 30, "image_path": "loved_our_chat.png", "sort_order": 1},
            {"code": "best_dinner_buddy", "name": "Best dinner buddy", "price_coins": 50, "image_path": "best_dinner_buddy.png", "sort_order": 2},
            {"code": "happy_birthday", "name": "Happy birthday", "price_coins": 60, "image_path": "happy_birthday.png", "sort_order": 3},
            {"code": "coffee_on_me", "name": "Coffee on me", "price_coins": 15, "image_path": "coffee_on_me.png", "sort_order": 4},
            {"code": "little_blooms", "name": "Little blooms", "price_coins": 25, "image_path": "little_blooms.png", "sort_order": 5},
            {"code": "cheers_to_you", "name": "Cheers to you", "price_coins": 35, "image_path": "cheers_to_you.png", "sort_order": 6},
            {"code": "warm_hug", "name": "Warm hug", "price_coins": 45, "image_path": "warm_hug.png", "sort_order": 7},
        ],
    )

    op.create_table(
        "user_coin_accounts",
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("balance_coins", sa.BigInteger(), server_default="40", nullable=False),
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
            "balance_coins >= 0",
            name="user_coin_accounts_balance_coins_check",
        ),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("user_id", name="user_coin_accounts_pkey"),
    )
    op.execute(
        "insert into user_coin_accounts (user_id) "
        "select id from users on conflict (user_id) do nothing"
    )

    op.drop_constraint(
        "chat_messages_type_check",
        "chat_messages",
        type_="check",
    )
    op.create_check_constraint(
        "chat_messages_type_check",
        "chat_messages",
        "type in ('text', 'gift')",
    )

    op.create_table(
        "gift_sends",
        sa.Column(
            "id",
            postgresql.UUID(as_uuid=True),
            server_default=sa.text("gen_random_uuid()"),
            nullable=False,
        ),
        sa.Column("sender_id", sa.BigInteger(), nullable=False),
        sa.Column("recipient_id", sa.BigInteger(), nullable=False),
        sa.Column("gift_id", sa.BigInteger(), nullable=False),
        sa.Column("chat_message_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column(
            "cost_coins",
            sa.BigInteger(),
            nullable=False,
            comment="Immutable snapshot of the gift price at send time.",
        ),
        sa.Column("balance_after", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint("cost_coins > 0", name="gift_sends_cost_coins_check"),
        sa.CheckConstraint("balance_after >= 0", name="gift_sends_balance_after_check"),
        sa.ForeignKeyConstraint(["sender_id"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["recipient_id"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["gift_id"], ["gifts.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(
            ["chat_message_id"],
            ["chat_messages.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="gift_sends_pkey"),
        sa.UniqueConstraint(
            "chat_message_id",
            name="gift_sends_chat_message_id_key",
        ),
    )
    op.create_index(
        "gift_sends_sender_id_created_at_idx",
        "gift_sends",
        ["sender_id", "created_at"],
    )
    op.create_index(
        "gift_sends_recipient_id_created_at_idx",
        "gift_sends",
        ["recipient_id", "created_at"],
    )
    op.create_index(
        "gift_sends_gift_id_idx",
        "gift_sends",
        ["gift_id"],
    )


def downgrade() -> None:
    op.drop_index("gift_sends_gift_id_idx", table_name="gift_sends")
    op.drop_index(
        "gift_sends_recipient_id_created_at_idx",
        table_name="gift_sends",
    )
    op.drop_index(
        "gift_sends_sender_id_created_at_idx",
        table_name="gift_sends",
    )
    op.drop_table("gift_sends")
    op.drop_constraint(
        "chat_messages_type_check",
        "chat_messages",
        type_="check",
    )
    op.create_check_constraint(
        "chat_messages_type_check",
        "chat_messages",
        "type = 'text'",
    )
    op.drop_table("user_coin_accounts")
    op.drop_index("gifts_active_sort_order_idx", table_name="gifts")
    op.drop_table("gifts")
