"""Add StoreKit transaction proof to coin purchases.

Revision ID: 2d4f8a6c1b90
Revises: 6a1f4d8c2b90
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "2d4f8a6c1b90"
down_revision: str | None = "6a1f4d8c2b90"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("coin_purchases", sa.Column("product_id", sa.Text()))
    op.add_column("coin_purchases", sa.Column("apple_transaction_id", sa.Text()))
    op.add_column("coin_purchases", sa.Column("receipt_data", sa.Text()))
    op.create_unique_constraint(
        "coin_purchases_apple_transaction_id_key",
        "coin_purchases",
        ["apple_transaction_id"],
    )
    op.create_check_constraint(
        "coin_purchases_storekit_fields_check",
        "coin_purchases",
        "(apple_transaction_id is null and product_id is null and receipt_data is null) or "
        "(length(btrim(apple_transaction_id)) > 0 and "
        "length(btrim(product_id)) > 0 and length(btrim(receipt_data)) > 0)",
    )


def downgrade() -> None:
    op.drop_constraint(
        "coin_purchases_storekit_fields_check",
        "coin_purchases",
        type_="check",
    )
    op.drop_constraint(
        "coin_purchases_apple_transaction_id_key",
        "coin_purchases",
        type_="unique",
    )
    op.drop_column("coin_purchases", "receipt_data")
    op.drop_column("coin_purchases", "apple_transaction_id")
    op.drop_column("coin_purchases", "product_id")
