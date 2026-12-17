from sqlalchemy import and_, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.plans import Location, location_translations
from app.schemas.location import DiningAreaResponse, DiscoverLocationResponse


async def list_discover_locations(
    db: AsyncSession,
    locale: str,
) -> list[DiscoverLocationResponse]:
    # 区域显示本地化名称，查询始终使用原名，切换语言后仍能恢复筛选。
    rows = await db.execute(
        select(
            Location.country_code,
            Location.city_code,
            func.coalesce(location_translations.c.city_name, Location.city_name),
            Location.area_name,
            func.coalesce(location_translations.c.area_name, Location.area_name),
        )
        .outerjoin(
            location_translations,
            and_(
                location_translations.c.location_id == Location.id,
                location_translations.c.locale == locale,
            ),
        )
        .order_by(Location.id)
    )
    cities = {}
    seen_areas = set()
    for country, code, name, area, translated in rows:
        key = (country, code)
        if key not in cities:
            cities[key] = DiscoverLocationResponse(country_code=country, city_code=code, city=name)
        if not area or (key, area) in seen_areas:
            continue
        seen_areas.add((key, area))
        cities[key].areas.append(DiningAreaResponse(code=area, name=translated))
    return list(cities.values())
