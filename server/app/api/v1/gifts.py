from typing import Annotated

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.core.asset_urls import gift_image_url
from app.db.session import get_db
from app.schemas.gift import GiftCatalogResponse, GiftResponse
from app.services.auth import AuthenticatedSession
from app.services.gifts import get_gift_catalog


router = APIRouter()


@router.get("", response_model=GiftCatalogResponse, summary="获取虚拟礼物目录")
async def get_gifts(
    request: Request,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> GiftCatalogResponse:
    catalog = await get_gift_catalog(db, authenticated.user.id)
    return GiftCatalogResponse(
        balance_coins=catalog.balance_coins,
        gifts=[
            GiftResponse(
                id=gift.id,
                code=gift.code,
                name=gift.name,
                price_coins=gift.price_coins,
                image_url=gift_image_url(gift.image_path, str(request.base_url)),
            )
            for gift in catalog.gifts
        ],
    )
