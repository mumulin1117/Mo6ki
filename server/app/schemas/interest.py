from pydantic import BaseModel, ConfigDict, Field


def _to_camel(value: str) -> str:
    first, *rest = value.split("_")
    return first + "".join(part.capitalize() for part in rest)


class InterestResponse(BaseModel):
    model_config = ConfigDict(
        alias_generator=_to_camel,
        populate_by_name=True,
    )

    code: str = Field(description="稳定的兴趣代码。")
    name: str = Field(description="兴趣显示名称。")
    icon_url: str | None = Field(description="由服务端托管的兴趣图标地址。")
    description: str | None = Field(description="兴趣说明。")
