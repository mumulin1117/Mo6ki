from dataclasses import dataclass

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.gift import Gift, UserCoinAccount


@dataclass(frozen=True, slots=True)
class GiftRecord:
    id: int
    code: str
    name: str
    price_coins: int
    image_path: str


@dataclass(frozen=True, slots=True)
class GiftCatalogRecord:
    balance_coins: int
    gifts: list[GiftRecord]


async def get_gift_catalog(
    db: AsyncSession,
    current_user_id: int,
) -> GiftCatalogRecord:
    account = await db.get(UserCoinAccount, current_user_id)
    if account is None:
        account = UserCoinAccount(user_id=current_user_id)
        db.add(account)
        await db.flush()
        await db.commit()
    gifts = list(
        (
            await db.scalars(
                select(Gift)
                .where(Gift.is_active.is_(True))
                .order_by(Gift.sort_order, Gift.id)
            )
        ).all()
    )
    return GiftCatalogRecord(
        balance_coins=account.balance_coins,
        gifts=[
            GiftRecord(
                id=gift.id,
                code=gift.code,
                name=gift.name,
                price_coins=gift.price_coins,
                image_path=gift.image_path,
            )
            for gift in gifts
        ],
    )
