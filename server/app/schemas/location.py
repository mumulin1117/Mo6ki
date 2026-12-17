from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.capitalize() for part in rest)


class DiningAreaResponse(BaseModel):
    code: str
    name: str


class DiscoverLocationResponse(BaseModel):
    model_config = ConfigDict(alias_generator=_to_camel, populate_by_name=True)

    country_code: str = Field(description="国家的 ISO 3166-1 alpha-2 编码。")
    city_code: str = Field(description="用于发现页筛选的城市编码。")
    city: str = Field(description="按请求语言本地化后的城市名称。")
    areas: list[DiningAreaResponse] = Field(default_factory=list)
