from sqlalchemy import and_, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.plans import Location, location_translations
from app.schemas.location import DiscoverLocationResponse


async def list_discover_locations(
    db: AsyncSession,
    locale: str,
) -> list[DiscoverLocationResponse]:
    localized_city = func.coalesce(
        location_translations.c.city_name,
        Location.city_name,
    ).label("city")
    position = func.row_number().over(
        partition_by=(Location.country_code, Location.city_code),
        order_by=Location.id,
    ).label("position")
    ranked_locations = (
        select(
            Location.id.label("location_id"),
            Location.country_code,
            Location.city_code,
            localized_city,
            position,
        )
        .outerjoin(
            location_translations,
            and_(
                location_translations.c.location_id == Location.id,
                location_translations.c.locale == locale,
            ),
        )
        .subquery()
    )
    rows = (
        await db.execute(
            select(
                ranked_locations.c.country_code,
                ranked_locations.c.city_code,
                ranked_locations.c.city,
            )
            .where(ranked_locations.c.position == 1)
            .order_by(ranked_locations.c.location_id)
        )
    ).all()
    return [
        DiscoverLocationResponse(
            country_code=country_code,
            city_code=city_code,
            city=city,
        )
        for country_code, city_code, city in rows
    ]
