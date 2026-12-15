from fastapi import FastAPI
from fastapi.routing import APIRoute
from sqlalchemy import func, text
from sqlalchemy.dialects.postgresql import insert

from app.db.session import SessionFactory
from app.models.observability import ApiEndpointCatalog


ENDPOINT_NAMES_ZH: dict[str, str] = {
    "submit_appeal": "提交账号申诉",
    "get_my_appeals": "获取我的账号申诉",
    "submit_safety_event": "提交安全事件",
    "get_my_safety_events": "获取我的安全事件",
    "get_reports_for_review": "获取待审核举报",
    "patch_report": "更新举报审核结果",
    "create_account_action": "执行用户账号操作",
    "get_appeals_for_review": "获取待审核申诉",
    "patch_appeal": "更新申诉审核结果",
    "get_safety_events_for_review": "获取安全事件列表",
    "patch_safety_event": "更新安全事件",
    "post_membership": "加入聚餐计划",
    "post_attendance_confirmation": "确认参加聚餐计划",
    "post_check_in": "聚餐计划签到",
    "post_finish": "结束聚餐计划",
    "post_restaurant_booking": "确认餐厅预订",
    "delete_membership": "退出聚餐计划",
}


def endpoint_code(method: str, route_template: str) -> str:
    return f"{method.lower()}:{route_template}"


def endpoint_name_zh(route: APIRoute) -> str:
    if route.name in ENDPOINT_NAMES_ZH:
        return ENDPOINT_NAMES_ZH[route.name]
    summary = (route.summary or "").strip()
    if summary and any("\u4e00" <= character <= "\u9fff" for character in summary):
        return summary
    return "未登记接口"


def _iter_api_routes(
    routes: list[object],
    *,
    prefix: str = "",
    inherited_tags: tuple[str, ...] = (),
):
    for route in routes:
        if isinstance(route, APIRoute):
            yield route, f"{prefix}{route.path}", (*inherited_tags, *route.tags)
            continue

        include_context = getattr(route, "include_context", None)
        original_router = getattr(route, "original_router", None)
        nested_routes = getattr(original_router, "routes", None)
        if include_context is None or nested_routes is None:
            continue
        yield from _iter_api_routes(
            nested_routes,
            prefix=f"{prefix}{include_context.prefix}",
            inherited_tags=(
                *inherited_tags,
                *(str(tag) for tag in include_context.tags),
            ),
        )


async def synchronize_endpoint_catalog(app: FastAPI) -> None:
    values: list[dict[str, object]] = []
    for route, route_template, tags in _iter_api_routes(app.routes):
        if not route_template.startswith("/api/v1/"):
            continue
        if route_template.startswith("/api/v1/admin/request-logs"):
            continue
        module = str(tags[0]) if tags else "其他"
        for method in sorted(route.methods or set()):
            if method not in {"DELETE", "GET", "PATCH", "POST", "PUT"}:
                continue
            values.append(
                {
                    "endpoint_code": endpoint_code(method, route_template),
                    "method": method,
                    "route_template": route_template,
                    "name_zh": endpoint_name_zh(route),
                    "module": module,
                    "description_zh": route.description or None,
                    "is_active": True,
                }
            )

    if not values:
        return
    async with SessionFactory() as db:
        for value in values:
            statement = insert(ApiEndpointCatalog).values(**value)
            await db.execute(
                statement.on_conflict_do_update(
                    index_elements=["method", "route_template"],
                    set_={
                        "endpoint_code": statement.excluded.endpoint_code,
                        "name_zh": statement.excluded.name_zh,
                        "module": statement.excluded.module,
                        "description_zh": statement.excluded.description_zh,
                        "is_active": True,
                        "updated_at": func.now(),
                    },
                )
            )
        await db.execute(
            text(
                """
                with unique_matches as (
                    select
                        logs.id as log_id,
                        min(catalog.id) as endpoint_id,
                        min(catalog.route_template) as route_template
                    from api_request_logs as logs
                    join api_endpoint_catalog as catalog
                      on catalog.method = logs.method
                     and (
                         catalog.route_template = logs.route_template
                         or right(
                             catalog.route_template,
                             char_length(logs.route_template)
                         ) = logs.route_template
                     )
                    where logs.endpoint_id is null
                    group by logs.id
                    having count(*) = 1
                )
                update api_request_logs as logs
                set
                    endpoint_id = unique_matches.endpoint_id,
                    route_template = unique_matches.route_template
                from unique_matches
                where logs.id = unique_matches.log_id
                """
            )
        )
        await db.commit()
