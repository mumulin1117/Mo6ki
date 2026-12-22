from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles

from app.api.router import api_router
from app.core.config import settings
from app.core.redis import close_redis
from app.db.session import close_database
from app.observability.catalog import synchronize_endpoint_catalog
from app.observability.middleware import ApiRequestLogMiddleware


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    await synchronize_endpoint_catalog(app)
    yield
    await close_redis()
    await close_database()


app = FastAPI(
    title=settings.app_name,
    description="Mivya 服务端接口文档。",
    version=settings.app_version,
    openapi_tags=[
        {"name": "健康检查", "description": "检查 API 进程及其依赖服务是否可用。"},
        {"name": "身份认证", "description": "发送邮箱验证码、创建登录会话和退出登录。"},
        {"name": "当前用户", "description": "读取当前已登录用户的信息。"},
        {"name": "兴趣标签", "description": "读取兴趣标签及其服务端图标地址。"},
    ],
    lifespan=lifespan,
)
app.add_middleware(ApiRequestLogMiddleware)
app.mount(
    "/assets/interests",
    StaticFiles(directory=Path(__file__).resolve().parent / "static/interests"),
    name="interest_assets",
)
app.mount(
    "/assets/gifts",
    StaticFiles(directory=Path(__file__).resolve().parent / "static/gifts"),
    name="gift_assets",
)
app.mount(
    "/admin/logs",
    StaticFiles(
        directory=Path(__file__).resolve().parent / "static/admin_logs",
        html=True,
    ),
    name="admin_logs",
)
app.include_router(api_router, prefix=settings.api_v1_prefix)
