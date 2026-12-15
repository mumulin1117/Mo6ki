from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.db.session import get_db
from app.schemas.coin import (
    CoinActivityItemResponse,
    CoinActivityResponse,
    CoinOverviewResponse,
    CoinPurchaseCompletionRequest,
    CoinPurchaseOrderCreateRequest,
    CoinPurchaseOrderResponse,
    CoinPurchaseOptionResponse,
    CoinPurchaseResponse,
)
from app.services.auth import AuthenticatedSession
from app.services.coins import (
    CoinActionError,
    complete_coin_purchase_order,
    create_coin_purchase_order,
    get_coin_activity,
    get_coin_overview,
)


router = APIRouter()


@router.get("", response_model=CoinOverviewResponse, summary="获取金币账户")
async def get_coins(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CoinOverviewResponse:
    overview = await get_coin_overview(db, authenticated.user.id)
    return CoinOverviewResponse(
        balance_coins=overview.balance_coins,
        purchase_options=[
            CoinPurchaseOptionResponse(
                code=option.code,
                title=option.title,
                amount_coins=option.amount_coins,
                price_display=option.price_display,
            )
            for option in overview.purchase_options
        ],
    )


@router.post(
    "/purchase-orders",
    response_model=CoinPurchaseOrderResponse,
    summary="创建金币购买订单",
)
async def create_purchase_order(
    payload: CoinPurchaseOrderCreateRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CoinPurchaseOrderResponse:
    try:
        order = await create_coin_purchase_order(
            db,
            authenticated.user.id,
            payload.product_id,
        )
    except CoinActionError as error:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(error),
        ) from error
    return CoinPurchaseOrderResponse(
        order_id=order.order_id,
        product_id=order.product_id,
        amount_coins=order.amount_coins,
    )


@router.post(
    "/purchase-orders/{order_id}/complete",
    response_model=CoinPurchaseResponse,
    summary="完成金币购买订单并下发金币",
    description="接收服务端订单号、App Receipt 和 Apple 交易号并完成入账。",
)
async def create_coin_purchase(
    order_id: UUID,
    payload: CoinPurchaseCompletionRequest,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
) -> CoinPurchaseResponse:
    try:
        result = await complete_coin_purchase_order(
            db,
            authenticated.user.id,
            order_id,
            payload.apple_transaction_id,
            payload.receipt_data,
        )
    except CoinActionError as error:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(error),
        ) from error
    return CoinPurchaseResponse(
        balance_coins=result.balance_coins,
        credited_coins=result.credited_coins,
        verified=True,
        apple_transaction_id=result.apple_transaction_id,
    )


@router.get(
    "/activity",
    response_model=CoinActivityResponse,
    summary="获取金币记录",
)
async def get_activity(
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
) -> CoinActivityResponse:
    records = await get_coin_activity(db, authenticated.user.id, limit)
    return CoinActivityResponse(
        items=[
            CoinActivityItemResponse(
                id=record.id,
                kind=record.kind,
                amount_coins=record.amount_coins,
                created_at=record.created_at,
                gift_name=record.gift_name,
                recipient_name=record.recipient_name,
            )
            for record in records
        ]
    )

