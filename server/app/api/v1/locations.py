from typing import Annotated

from fastapi import APIRouter, Depends, Header, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.dependencies import get_authenticated_session
from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.location import DiscoverLocationResponse
from app.services.auth import AuthenticatedSession
from app.services.locations import list_discover_locations


router = APIRouter()


@router.get(
    "",
    response_model=list[DiscoverLocationResponse],
    summary="获取发现页城市",
    description="返回发现页可用于计划筛选的本地化城市列表。",
)
async def get_locations(
    response: Response,
    authenticated: Annotated[AuthenticatedSession, Depends(get_authenticated_session)],
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> list[DiscoverLocationResponse]:
    del authenticated
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    return await list_discover_locations(db=db, locale=locale)
