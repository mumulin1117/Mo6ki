"""Add idempotent prototype coin purchases.

Revision ID: 3b7e1c9a5d20
Revises: c5a8e1d7f302
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = "3b7e1c9a5d20"
down_revision: str | None = "c5a8e1d7f302"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "coin_purchases",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            nullable=False,
        ),
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "client_request_id",
            postgresql.UUID(as_uuid=True),
            nullable=False,
        ),
        sa.Column("option_code", sa.Text(), nullable=False),
        sa.Column("amount_coins", sa.BigInteger(), nullable=False),
        sa.Column("balance_after", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "amount_coins > 0",
            name="coin_purchases_amount_coins_check",
        ),
        sa.CheckConstraint(
            "balance_after >= 0",
            name="coin_purchases_balance_after_check",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="coin_purchases_pkey"),
        sa.UniqueConstraint(
            "user_id",
            "client_request_id",
            name="coin_purchases_user_id_client_request_id_key",
        ),
    )
    op.create_index(
        "coin_purchases_user_id_created_at_id_idx",
        "coin_purchases",
        ["user_id", "created_at", "id"],
    )


def downgrade() -> None:
    op.drop_index(
        "coin_purchases_user_id_created_at_id_idx",
        table_name="coin_purchases",
    )
    op.drop_table("coin_purchases")

