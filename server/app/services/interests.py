from dataclasses import dataclass

from sqlalchemy import and_, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.identity import Interest, interest_translations


@dataclass(frozen=True)
class LocalizedInterest:
    code: str
    name: str
    icon_path: str | None
    description: str | None


async def list_active_interests(
    db: AsyncSession,
    locale: str,
) -> list[LocalizedInterest]:
    rows = (
        await db.execute(
            select(
                Interest.code,
                func.coalesce(interest_translations.c.name, Interest.name),
                Interest.icon_path,
                func.coalesce(
                    interest_translations.c.description,
                    Interest.description,
                ),
            )
            .outerjoin(
                interest_translations,
                and_(
                    interest_translations.c.interest_id == Interest.id,
                    interest_translations.c.locale == locale,
                ),
            )
            .where(Interest.is_active.is_(True))
            .order_by(Interest.sort_order, Interest.id)
        )
    ).all()
    return [
        LocalizedInterest(
            code=code,
            name=name,
            icon_path=icon_path,
            description=description,
        )
        for code, name, icon_path, description in rows
    ]
