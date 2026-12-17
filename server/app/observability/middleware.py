import logging
from datetime import datetime, timezone
from time import perf_counter
from uuid import UUID, uuid4

from fastapi.routing import APIRoute
from sqlalchemy import select
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.requests import Request
from starlette.responses import Response
from starlette.routing import NoMatchFound

from app.db.session import SessionFactory
from app.models.observability import ApiEndpointCatalog, ApiRequestLog


logger = logging.getLogger(__name__)

_REDACTED_QUERY_KEYS = {
    "access_token",
    "authorization",
    "code",
    "password",
    "refresh_token",
    "token",
    "verification_code",
}
_MAX_QUERY_VALUE_LENGTH = 500
_MAX_HEADER_LENGTH = 1000
_MAX_ERROR_LENGTH = 2000


def _sanitize_query_params(request: Request) -> dict[str, object]:
    values: dict[str, list[str]] = {}
    for key, value in request.query_params.multi_items():
        normalized_key = key.lower()
        safe_value = (
            "[REDACTED]"
            if normalized_key in _REDACTED_QUERY_KEYS
            else value[:_MAX_QUERY_VALUE_LENGTH]
        )
        values.setdefault(key, []).append(safe_value)
    return {
        key: items[0] if len(items) == 1 else items
        for key, items in values.items()
    }


def _safe_header(value: str | None, maximum_length: int = _MAX_HEADER_LENGTH) -> str | None:
    if value is None:
        return None
    normalized = value.strip()
    return normalized[:maximum_length] or None


def _full_route_template(request: Request) -> str:
    route = request.scope.get("route")
    if not isinstance(route, APIRoute):
        return request.url.path

    registered_template = route.path
    if registered_template.startswith("/api/v1/"):
        return registered_template
    if not request.path_params:
        return request.url.path

    try:
        rendered_route = str(
            route.url_path_for(
                route.name,
                **{
                    key: str(value)
                    for key, value in request.path_params.items()
                },
            )
        )
    except (KeyError, NoMatchFound):
        return registered_template

    if rendered_route and request.url.path.endswith(rendered_route):
        prefix = request.url.path[: -len(rendered_route)].rstrip("/")
        return f"{prefix}/{registered_template.lstrip('/')}"
    return registered_template


class ApiRequestLogMiddleware(BaseHTTPMiddleware):
    async def dispatch(
        self,
        request: Request,
        call_next: RequestResponseEndpoint,
    ) -> Response:
        # 日志表仅记录业务方法。预检等请求仍按原有路由响应。
        if request.method not in {"GET", "POST", "PUT", "PATCH", "DELETE"}:
            return await call_next(request)
        if not request.url.path.startswith("/api/v1/") or request.url.path.startswith(
            "/api/v1/admin/request-logs"
        ):
            return await call_next(request)

        request_id = uuid4()
        started_at = datetime.now(timezone.utc)
        started_clock = perf_counter()
        response_status = 500
        error_type: str | None = None
        error_message: str | None = None

        try:
            response = await call_next(request)
            response_status = response.status_code
            response.headers["X-Request-ID"] = str(request_id)
        except Exception as error:
            error_type = type(error).__name__[:200]
            error_message = str(error)[:_MAX_ERROR_LENGTH] or None
            await self._save_log(
                request=request,
                request_id=request_id,
                started_at=started_at,
                started_clock=started_clock,
                response_status=response_status,
                error_type=error_type,
                error_message=error_message,
            )
            raise

        await self._save_log(
            request=request,
            request_id=request_id,
            started_at=started_at,
            started_clock=started_clock,
            response_status=response_status,
            error_type=error_type,
            error_message=error_message,
        )
        return response

    async def _save_log(
        self,
        *,
        request: Request,
        request_id: UUID,
        started_at: datetime,
        started_clock: float,
        response_status: int,
        error_type: str | None,
        error_message: str | None,
    ) -> None:
        completed_at = datetime.now(timezone.utc)
        duration_ms = max(0, round((perf_counter() - started_clock) * 1000))
        route_template = _full_route_template(request)
        method = request.method.upper()

        try:
            async with SessionFactory() as db:
                endpoint_id = await db.scalar(
                    select(ApiEndpointCatalog.id).where(
                        ApiEndpointCatalog.method == method,
                        ApiEndpointCatalog.route_template == route_template,
                    )
                )
                db.add(
                    ApiRequestLog(
                        request_id=request_id,
                        trace_id=_safe_header(
                            request.headers.get("X-Trace-ID"),
                            maximum_length=200,
                        ),
                        endpoint_id=endpoint_id,
                        user_id=getattr(request.state, "authenticated_user_id", None),
                        user_email_snapshot=getattr(
                            request.state,
                            "authenticated_user_email",
                            None,
                        ),
                        user_nickname_snapshot=getattr(
                            request.state,
                            "authenticated_user_nickname",
                            None,
                        ),
                        method=method,
                        route_template=route_template[:500],
                        request_path=request.url.path[:2000],
                        query_params=_sanitize_query_params(request),
                        response_status=response_status,
                        duration_ms=duration_ms,
                        client_ip=request.client.host if request.client else None,
                        user_agent=_safe_header(request.headers.get("User-Agent")),
                        error_type=error_type,
                        error_message=error_message,
                        started_at=started_at,
                        completed_at=completed_at,
                    )
                )
                await db.commit()
        except Exception:
            logger.exception("Failed to persist API request log")
