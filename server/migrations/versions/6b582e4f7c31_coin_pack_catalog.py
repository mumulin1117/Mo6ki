"""更新七档金币套餐，按美元价格从低到高展示。"""

from alembic import op
import sqlalchemy as sa


revision = "6b582e4f7c31"
down_revision = "50cb96a228e4"
branch_labels = None
depends_on = None


# 商品编号、价格（美分）、新金币数、回退时恢复的原金币数。
PRODUCTS = (
    ("thvrndnyludgziji", 99, 155, 400),
    ("ategnbwftghjiekk", 199, 325, 800),
    ("wrpccsflgoiwpkjn", 499, 655, 2450),
    ("nlvyzrwarnzvqcfg", 999, 1355, 5150),
    ("dzxinujbayrurprt", 1999, 2755, 10800),
    ("jmuswgroxipilzhq", 4999, 5750, 29400),
    ("dsykqbjphwlqnzzd", 9999, 12500, 63700),
)


def set_catalog(*, previous: bool) -> None:
    # 只调整商品目录。已创建的订单继续使用下单时记录的金币数量。
    statement = sa.text("""
        INSERT INTO coin_purchase_products
            (product_id, title, amount_coins, price_display, sort_order, is_visible)
        VALUES
            (:product_id, :title, :amount, :price, :position, :visible)
        ON CONFLICT (product_id) DO UPDATE SET
            title = EXCLUDED.title,
            amount_coins = EXCLUDED.amount_coins,
            price_display = EXCLUDED.price_display,
            sort_order = EXCLUDED.sort_order,
            is_visible = EXCLUDED.is_visible,
            updated_at = now()
    """)
    for position, (product_id, cents, amount, old_amount) in enumerate(PRODUCTS):
        visible = True
        if previous:
            amount = old_amount
            visible = position < 3
        op.execute(statement.bindparams(
            product_id=product_id,
            title=f"{amount:,} coins",
            amount=amount,
            price=f"${cents // 100}.{cents % 100:02d}",
            position=position,
            visible=visible,
        ))


def upgrade() -> None:
    set_catalog(previous=False)


def downgrade() -> None:
    set_catalog(previous=True)
