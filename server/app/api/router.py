from fastapi import APIRouter

from app.api.v1.auth import router as auth_router
from app.api.v1.admin_logs import router as admin_logs_router
from app.api.v1.chats import router as chats_router
from app.api.v1.coins import router as coins_router
from app.api.v1.health import router as health_router
from app.api.v1.friends import router as friends_router
from app.api.v1.gifts import router as gifts_router
from app.api.v1.interests import router as interests_router
from app.api.v1.locations import router as locations_router
from app.api.v1.moderation import router as moderation_router
from app.api.v1.me import router as me_router
from app.api.v1.plans import router as plans_router
from app.api.v1.profile_preferences import router as profile_preferences_router


api_router = APIRouter()
api_router.include_router(
    admin_logs_router,
    prefix="/admin/request-logs",
    tags=["接口日志管理"],
)
api_router.include_router(health_router, prefix="/health", tags=["健康检查"])
api_router.include_router(auth_router, prefix="/auth", tags=["身份认证"])
api_router.include_router(chats_router, prefix="/chats", tags=["消息"])
api_router.include_router(coins_router, prefix="/coins", tags=["金币"])
api_router.include_router(friends_router, prefix="/friends", tags=["好友"])
api_router.include_router(gifts_router, prefix="/gifts", tags=["虚拟礼物"])
api_router.include_router(me_router, prefix="/me", tags=["当前用户"])
api_router.include_router(interests_router, prefix="/interests", tags=["兴趣标签"])
api_router.include_router(locations_router, prefix="/locations", tags=["位置"])
api_router.include_router(moderation_router, prefix="/moderation", tags=["审核与安全"])
api_router.include_router(plans_router, prefix="/plans", tags=["发现计划"])
api_router.include_router(
    profile_preferences_router,
    prefix="/profile-preferences",
    tags=["资料偏好"],
)
