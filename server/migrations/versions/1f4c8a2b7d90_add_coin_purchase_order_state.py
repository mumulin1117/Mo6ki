"""Add server-created coin purchase order state.

Revision ID: 1f4c8a2b7d90
Revises: 7e2a9c4d6f10
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "1f4c8a2b7d90"
down_revision: str | None = "7e2a9c4d6f10"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(
        "coin_purchases_storekit_fields_check",
        "coin_purchases",
        type_="check",
    )
    op.drop_constraint(
        "coin_purchases_user_id_client_request_id_key",
        "coin_purchases",
        type_="unique",
    )
    op.create_table(
        "coin_purchase_products",
        sa.Column("product_id", sa.Text(), nullable=False),
        sa.Column("title", sa.Text(), nullable=False),
        sa.Column("amount_coins", sa.BigInteger(), nullable=False),
        sa.Column("price_display", sa.Text(), nullable=False),
        sa.Column("sort_order", sa.Integer(), nullable=False),
        sa.Column(
            "is_visible",
            sa.Boolean(),
            nullable=False,
            server_default=sa.text("true"),
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "char_length(btrim(product_id)) between 1 and 100",
            name="coin_purchase_products_product_id_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(title)) between 1 and 100",
            name="coin_purchase_products_title_length_check",
        ),
        sa.CheckConstraint(
            "amount_coins > 0",
            name="coin_purchase_products_amount_coins_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(price_display)) between 1 and 50",
            name="coin_purchase_products_price_display_length_check",
        ),
        sa.CheckConstraint(
            "sort_order >= 0",
            name="coin_purchase_products_sort_order_check",
        ),
        sa.PrimaryKeyConstraint(
            "product_id",
            name="coin_purchase_products_pkey",
        ),
    )
    op.create_index(
        "coin_purchase_products_visible_sort_order_idx",
        "coin_purchase_products",
        ["is_visible", "sort_order"],
    )
    products = sa.table(
        "coin_purchase_products",
        sa.column("product_id", sa.Text()),
        sa.column("title", sa.Text()),
        sa.column("amount_coins", sa.BigInteger()),
        sa.column("price_display", sa.Text()),
        sa.column("sort_order", sa.Integer()),
        sa.column("is_visible", sa.Boolean()),
    )
    op.bulk_insert(
        products,
        [
            {
                "product_id": "thvrndnyludgziji",
                "title": "400 coins",
                "amount_coins": 400,
                "price_display": "$0.99",
                "sort_order": 0,
                "is_visible": True,
            },
            {
                "product_id": "ategnbwftghjiekk",
                "title": "800 coins",
                "amount_coins": 800,
                "price_display": "$1.99",
                "sort_order": 1,
                "is_visible": True,
            },
            {
                "product_id": "wrpccsflgoiwpkjn",
                "title": "2,450 coins",
                "amount_coins": 2_450,
                "price_display": "$4.99",
                "sort_order": 2,
                "is_visible": True,
            },
            {
                "product_id": "nlvyzrwarnzvqcfg",
                "title": "5,150 coins",
                "amount_coins": 5_150,
                "price_display": "$9.99",
                "sort_order": 3,
                "is_visible": False,
            },
            {
                "product_id": "dzxinujbayrurprt",
                "title": "10,800 coins",
                "amount_coins": 10_800,
                "price_display": "$19.99",
                "sort_order": 4,
                "is_visible": False,
            },
            {
                "product_id": "jmuswgroxipilzhq",
                "title": "29,400 coins",
                "amount_coins": 29_400,
                "price_display": "$49.99",
                "sort_order": 5,
                "is_visible": False,
            },
            {
                "product_id": "dsykqbjphwlqnzzd",
                "title": "63,700 coins",
                "amount_coins": 63_700,
                "price_display": "$99.99",
                "sort_order": 6,
                "is_visible": False,
            },
        ],
    )
    op.alter_column(
        "coin_purchases",
        "client_request_id",
        new_column_name="order_id",
    )
    op.add_column(
        "coin_purchases",
        sa.Column(
            "status",
            sa.Text(),
            nullable=False,
            server_default="completed",
        ),
    )
    op.add_column(
        "coin_purchases",
        sa.Column("completed_at", sa.DateTime(timezone=True)),
    )
    op.execute(
        "update coin_purchases set completed_at = created_at where completed_at is null"
    )
    op.execute(
        "update coin_purchases set product_id = option_code where product_id is null"
    )
    op.execute(
        "insert into coin_purchase_products "
        "(product_id, title, amount_coins, price_display, sort_order, is_visible) "
        "select product_id, max(amount_coins)::text || ' coins', max(amount_coins), "
        "'Unavailable', 10000 + row_number() over (order by product_id), false "
        "from coin_purchases where product_id is not null "
        "and not exists (select 1 from coin_purchase_products product "
        "where product.product_id = coin_purchases.product_id) "
        "group by product_id"
    )
    op.alter_column("coin_purchases", "product_id", nullable=False)
    op.create_foreign_key(
        "coin_purchases_product_id_fkey",
        "coin_purchases",
        "coin_purchase_products",
        ["product_id"],
        ["product_id"],
        ondelete="RESTRICT",
    )
    op.create_index(
        "coin_purchases_product_id_idx",
        "coin_purchases",
        ["product_id"],
    )
    op.drop_column("coin_purchases", "option_code")
    op.alter_column("coin_purchases", "balance_after", nullable=True)
    op.create_unique_constraint(
        "coin_purchases_user_id_order_id_key",
        "coin_purchases",
        ["user_id", "order_id"],
    )
    op.create_check_constraint(
        "coin_purchases_status_check",
        "coin_purchases",
        "status in ('pending', 'completed')",
    )
    op.create_check_constraint(
        "coin_purchases_state_fields_check",
        "coin_purchases",
        "(status = 'pending' and apple_transaction_id is null and receipt_data is null and "
        "balance_after is null and completed_at is null) or "
        "(status = 'completed' and balance_after is not null and "
        "completed_at is not null and "
        "((apple_transaction_id is null and receipt_data is null) or "
        "(length(btrim(apple_transaction_id)) > 0 and "
        "length(btrim(receipt_data)) > 0)))",
    )
    op.create_index(
        "coin_purchases_user_id_status_created_at_idx",
        "coin_purchases",
        ["user_id", "status", "created_at"],
    )
    op.alter_column("coin_purchases", "status", server_default=None)


def downgrade() -> None:
    op.drop_index(
        "coin_purchases_user_id_status_created_at_idx",
        table_name="coin_purchases",
    )
    op.drop_constraint(
        "coin_purchases_state_fields_check",
        "coin_purchases",
        type_="check",
    )
    op.drop_constraint(
        "coin_purchases_status_check",
        "coin_purchases",
        type_="check",
    )
    op.drop_constraint(
        "coin_purchases_user_id_order_id_key",
        "coin_purchases",
        type_="unique",
    )
    op.execute("delete from coin_purchases where status = 'pending'")
    op.add_column(
        "coin_purchases",
        sa.Column("option_code", sa.Text()),
    )
    op.execute("update coin_purchases set option_code = product_id")
    op.alter_column("coin_purchases", "option_code", nullable=False)
    op.drop_index(
        "coin_purchases_product_id_idx",
        table_name="coin_purchases",
    )
    op.drop_constraint(
        "coin_purchases_product_id_fkey",
        "coin_purchases",
        type_="foreignkey",
    )
    op.alter_column("coin_purchases", "product_id", nullable=True)
    op.execute(
        "update coin_purchases set product_id = null "
        "where apple_transaction_id is null and receipt_data is null"
    )
    op.alter_column("coin_purchases", "balance_after", nullable=False)
    op.drop_column("coin_purchases", "completed_at")
    op.drop_column("coin_purchases", "status")
    op.alter_column(
        "coin_purchases",
        "order_id",
        new_column_name="client_request_id",
    )
    op.create_unique_constraint(
        "coin_purchases_user_id_client_request_id_key",
        "coin_purchases",
        ["user_id", "client_request_id"],
    )
    op.create_check_constraint(
        "coin_purchases_storekit_fields_check",
        "coin_purchases",
        "(apple_transaction_id is null and product_id is null and receipt_data is null) or "
        "(length(btrim(apple_transaction_id)) > 0 and "
        "length(btrim(product_id)) > 0 and length(btrim(receipt_data)) > 0)",
    )
    op.drop_index(
        "coin_purchase_products_visible_sort_order_idx",
        table_name="coin_purchase_products",
    )
    op.drop_table("coin_purchase_products")
