from typing import Annotated

from fastapi import APIRouter, Depends, Header, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.profile import (
    PreferenceOptionResponse,
    ProfilePreferenceCatalogResponse,
)
from app.services.profiles import list_profile_preference_catalogs


router = APIRouter()


@router.get(
    "",
    response_model=ProfilePreferenceCatalogResponse,
    summary="获取资料偏好选项",
    description="返回资料完善第二步所需的全部服务端选项与默认值。",
)
async def get_profile_preferences(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> ProfilePreferenceCatalogResponse:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    catalogs = await list_profile_preference_catalogs(db, locale)

    def serialize(items: list) -> list[PreferenceOptionResponse]:
        return [
            PreferenceOptionResponse(
                code=item.code,
                name=item.name,
                description=item.description,
            )
            for item in items
        ]

    return ProfilePreferenceCatalogResponse(
        meal_price_preferences=serialize(catalogs["meal_price_preferences"]),
        dietary_preferences=serialize(catalogs["dietary_preferences"]),
        food_restrictions=serialize(catalogs["food_restrictions"]),
        languages=serialize(catalogs["languages"]),
        social_preferences=serialize(catalogs["social_preferences"]),
    )
