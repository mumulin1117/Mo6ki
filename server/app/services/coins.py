from dataclasses import dataclass
from datetime import UTC, datetime
from uuid import UUID, uuid4

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.gift import (
    CoinPurchase,
    CoinPurchaseProduct,
    Gift,
    GiftSend,
    UserCoinAccount,
)
from app.models.identity import Profile


@dataclass(frozen=True, slots=True)
class CoinPurchaseOptionRecord:
    code: str
    title: str
    amount_coins: int
    price_display: str


@dataclass(frozen=True, slots=True)
class CoinOverviewRecord:
    balance_coins: int
    purchase_options: tuple[CoinPurchaseOptionRecord, ...]


@dataclass(frozen=True, slots=True)
class CoinPurchaseOrderRecord:
    order_id: UUID
    product_id: str
    amount_coins: int


@dataclass(frozen=True, slots=True)
class CoinPurchaseResult:
    balance_coins: int
    credited_coins: int
    apple_transaction_id: str


@dataclass(frozen=True, slots=True)
class CoinActivityRecord:
    id: str
    kind: str
    amount_coins: int
    created_at: datetime
    gift_name: str | None = None
    recipient_name: str | None = None


class CoinActionError(Exception):
    pass


async def get_coin_overview(
    db: AsyncSession,
    current_user_id: int,
) -> CoinOverviewRecord:
    account = await _get_or_create_account(db, current_user_id)
    products = tuple(
        (
            await db.scalars(
                select(CoinPurchaseProduct)
                .where(CoinPurchaseProduct.is_visible.is_(True))
                .order_by(
                    CoinPurchaseProduct.sort_order,
                    CoinPurchaseProduct.product_id,
                )
            )
        ).all()
    )
    return CoinOverviewRecord(
        balance_coins=account.balance_coins,
        purchase_options=tuple(
            CoinPurchaseOptionRecord(
                code=product.product_id,
                title=product.title,
                amount_coins=product.amount_coins,
                price_display=product.price_display,
            )
            for product in products
        ),
    )


async def create_coin_purchase_order(
    db: AsyncSession,
    current_user_id: int,
    product_id: str,
) -> CoinPurchaseOrderRecord:
    product = await db.get(CoinPurchaseProduct, product_id)
    if product is None:
        raise CoinActionError("COIN_PURCHASE_OPTION_NOT_FOUND")

    purchase = CoinPurchase(
        user_id=current_user_id,
        order_id=uuid4(),
        status="pending",
        product_id=product.product_id,
        amount_coins=product.amount_coins,
    )
    db.add(purchase)
    await db.flush()
    await db.commit()
    return CoinPurchaseOrderRecord(
        order_id=purchase.order_id,
        product_id=product.product_id,
        amount_coins=product.amount_coins,
    )


async def complete_coin_purchase_order(
    db: AsyncSession,
    current_user_id: int,
    order_id: UUID,
    apple_transaction_id: str,
    receipt_data: str,
) -> CoinPurchaseResult:
    purchase = await db.scalar(
        select(CoinPurchase)
        .where(
            CoinPurchase.user_id == current_user_id,
            CoinPurchase.order_id == order_id,
        )
        .with_for_update()
    )
    if purchase is None:
        raise CoinActionError("COIN_PURCHASE_ORDER_NOT_FOUND")
    if purchase.status == "completed":
        if purchase.apple_transaction_id != apple_transaction_id:
            raise CoinActionError("COIN_PURCHASE_ORDER_ALREADY_COMPLETED")
        await db.commit()
        return CoinPurchaseResult(
            balance_coins=purchase.balance_after or 0,
            credited_coins=purchase.amount_coins,
            apple_transaction_id=apple_transaction_id,
        )

    claimed_purchase = await db.scalar(
        select(CoinPurchase).where(
            CoinPurchase.apple_transaction_id == apple_transaction_id
        )
    )
    if claimed_purchase is not None:
        raise CoinActionError("APPLE_TRANSACTION_ALREADY_CLAIMED")

    account = await db.scalar(
        select(UserCoinAccount)
        .where(UserCoinAccount.user_id == current_user_id)
        .with_for_update()
    )
    if account is None:
        account = UserCoinAccount(user_id=current_user_id)
        db.add(account)
        await db.flush()

    completed_at = datetime.now(UTC)
    account.balance_coins += purchase.amount_coins
    account.updated_at = completed_at
    purchase.status = "completed"
    purchase.apple_transaction_id = apple_transaction_id
    purchase.receipt_data = receipt_data
    purchase.balance_after = account.balance_coins
    purchase.completed_at = completed_at
    await db.flush()
    await db.commit()
    return CoinPurchaseResult(
        balance_coins=account.balance_coins,
        credited_coins=purchase.amount_coins,
        apple_transaction_id=apple_transaction_id,
    )


async def get_coin_activity(
    db: AsyncSession,
    current_user_id: int,
    limit: int,
) -> list[CoinActivityRecord]:
    purchases = list(
        (
            await db.scalars(
                select(CoinPurchase)
                .where(
                    CoinPurchase.user_id == current_user_id,
                    CoinPurchase.status == "completed",
                )
                .order_by(CoinPurchase.created_at.desc(), CoinPurchase.id.desc())
                .limit(limit)
            )
        ).all()
    )
    gift_rows = list(
        (
            await db.execute(
                select(GiftSend, Gift.name, Profile.name)
                .join(Gift, Gift.id == GiftSend.gift_id)
                .outerjoin(Profile, Profile.user_id == GiftSend.recipient_id)
                .where(GiftSend.sender_id == current_user_id)
                .order_by(GiftSend.created_at.desc(), GiftSend.id.desc())
                .limit(limit)
            )
        ).all()
    )

    records = [
        CoinActivityRecord(
            id=f"purchase-{purchase.id}",
            kind="purchase",
            amount_coins=purchase.amount_coins,
            created_at=purchase.created_at,
        )
        for purchase in purchases
    ]
    records.extend(
        CoinActivityRecord(
            id=f"gift-{gift_send.id}",
            kind="gift",
            amount_coins=-gift_send.cost_coins,
            created_at=gift_send.created_at,
            gift_name=gift_name,
            recipient_name=recipient_name,
        )
        for gift_send, gift_name, recipient_name in gift_rows
    )
    records.sort(key=lambda item: (item.created_at, item.id), reverse=True)
    return records[:limit]


async def _get_or_create_account(
    db: AsyncSession,
    current_user_id: int,
) -> UserCoinAccount:
    account = await db.get(UserCoinAccount, current_user_id)
    if account is not None:
        return account
    account = UserCoinAccount(user_id=current_user_id)
    db.add(account)
    await db.flush()
    await db.commit()
    return account

