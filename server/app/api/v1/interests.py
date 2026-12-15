from typing import Annotated

from fastapi import APIRouter, Depends, Header, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.i18n import resolve_locale
from app.schemas.interest import InterestResponse
from app.services.interests import list_active_interests


router = APIRouter()


@router.get(
    "",
    response_model=list[InterestResponse],
    summary="获取兴趣标签",
    description="按展示顺序返回启用的兴趣标签及服务端图标地址。",
)
async def get_interests(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    accept_language: Annotated[str | None, Header()] = None,
) -> list[InterestResponse]:
    locale = resolve_locale(accept_language)
    response.headers["Content-Language"] = locale
    interests = await list_active_interests(db, locale)
    return [
        InterestResponse(
            code=interest.code,
            name=interest.name,
            icon_url=(
                str(request.url_for("interest_assets", path=interest.icon_path))
                if interest.icon_path is not None
                else None
            ),
            description=interest.description,
        )
        for interest in interests
    ]
