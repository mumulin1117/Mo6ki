from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    parts = value.split("_")
    return parts[0] + "".join(part.title() for part in parts[1:])


class CoinSchema(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)


class CoinPurchaseOptionResponse(CoinSchema):
    code: str
    title: str
    amount_coins: int
    price_display: str


class CoinOverviewResponse(CoinSchema):
    balance_coins: int
    purchase_options: list[CoinPurchaseOptionResponse]


class CoinPurchaseOrderCreateRequest(CoinSchema):
    product_id: str = Field(min_length=1, max_length=100)


class CoinPurchaseOrderResponse(CoinSchema):
    order_id: UUID
    product_id: str
    amount_coins: int


class CoinPurchaseCompletionRequest(CoinSchema):
    apple_transaction_id: str = Field(min_length=1, max_length=255)
    receipt_data: str = Field(min_length=1, max_length=2_000_000)


class CoinPurchaseResponse(CoinSchema):
    balance_coins: int
    credited_coins: int
    verified: bool = True
    apple_transaction_id: str


class CoinActivityItemResponse(CoinSchema):
    id: str
    kind: Literal["purchase", "gift"]
    amount_coins: int
    created_at: datetime
    gift_name: str | None = None
    recipient_name: str | None = None


class CoinActivityResponse(CoinSchema):
    items: list[CoinActivityItemResponse]

