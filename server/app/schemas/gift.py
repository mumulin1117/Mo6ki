from pydantic import BaseModel, ConfigDict


def _to_camel(value: str) -> str:
    parts = value.split("_")
    return parts[0] + "".join(part.title() for part in parts[1:])


class GiftSchema(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)


class GiftResponse(GiftSchema):
    id: int
    code: str
    name: str
    price_coins: int
    image_url: str


class GiftCatalogResponse(GiftSchema):
    balance_coins: int
    gifts: list[GiftResponse]
