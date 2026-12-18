from dataclasses import asdict, dataclass
from datetime import UTC, datetime
import hashlib
import json
import secrets

from redis.asyncio import Redis
from sqlalchemy import delete, exists, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.config import settings
from app.core.security import generate_auth_token, hash_auth_token
from app.models.chat import ChatMessage, ConversationMember
from app.models.identity import (
    AuthIdentity,
    AuthSession,
    Profile,
    User,
    user_blocks,
    user_food_restrictions,
    user_friend_requests,
    user_friendships,
    user_interests,
    user_languages,
)
from app.models.gift import CoinPurchase, UserCoinAccount
from app.models.plans import Plan, PlanMembership
from app.models.moderation import SupportRequest
from app.schemas.auth import CurrentUserResponse, EmailSessionResponse, PendingRegistration
from app.schemas.profile import ConfirmedProfileRequest
from app.services.profiles import complete_profile_setup


@dataclass(frozen=True, slots=True)
class AuthenticatedSession:
    session: AuthSession
    user: User


class AccountUnavailableError(Exception):
    pass


async def delete_account(db: AsyncSession, user: User) -> None:
    now = datetime.now(UTC)
    user_id = user.id

    await db.execute(delete(SupportRequest).where(SupportRequest.user_id == user_id))
    await db.execute(delete(AuthSession).where(AuthSession.user_id == user_id))
    await db.execute(delete(AuthIdentity).where(AuthIdentity.user_id == user_id))
    await db.execute(delete(user_interests).where(user_interests.c.user_id == user_id))
    await db.execute(
        delete(user_food_restrictions).where(
            user_food_restrictions.c.user_id == user_id
        )
    )
    await db.execute(delete(user_languages).where(user_languages.c.user_id == user_id))
    await db.execute(
        delete(user_friendships).where(
            or_(
                user_friendships.c.user_id == user_id,
                user_friendships.c.friend_user_id == user_id,
            )
        )
    )
    await db.execute(
        delete(user_friend_requests).where(
            or_(
                user_friend_requests.c.requester_user_id == user_id,
                user_friend_requests.c.recipient_user_id == user_id,
            )
        )
    )
    await db.execute(
        delete(user_blocks).where(
            or_(
                user_blocks.c.blocker_user_id == user_id,
                user_blocks.c.blocked_user_id == user_id,
            )
        )
    )
    await db.execute(
        delete(PlanMembership).where(PlanMembership.user_id == user_id)
    )
    await db.execute(
        update(Plan)
        .where(
            Plan.host_id == user_id,
            Plan.status.not_in(("completed", "cancelled", "suspended")),
        )
        .values(
            status="cancelled",
            updated_at=now,
            version=Plan.version + 1,
        )
    )
    await db.execute(
        delete(ConversationMember).where(ConversationMember.user_id == user_id)
    )
    await db.execute(delete(ChatMessage).where(ChatMessage.sender_id == user_id))
    await db.execute(delete(CoinPurchase).where(CoinPurchase.user_id == user_id))
    await db.execute(
        delete(UserCoinAccount).where(UserCoinAccount.user_id == user_id)
    )

    profile = user.profile
    if profile is not None:
        profile.name = None
        profile.birth_date = None
        profile.bio = None
        profile.avatar_url = None
        profile.city_code = None
        profile.meal_price_preference_id = None
        profile.dietary_preference_id = None
        profile.social_preference_id = None
        profile.food_restriction_notes = None
        profile.community_rules_version = None
        profile.community_rules_accepted_at = None
        profile.updated_at = now

    user.email = None
    user.status = "deleted"
    user.email_verified_at = None
    user.last_active_at = None
    user.updated_at = now
    user.deleted_at = now
    await db.commit()


def serialize_current_user(user: User) -> CurrentUserResponse:
    profile = user.profile
    if profile is None:
        raise RuntimeError("Authenticated user has no profile")
    return CurrentUserResponse(
        business_id=profile.business_id,
        email=user.email,
        status=user.status,
        name=profile.name,
        birth_date=profile.birth_date,
        bio=profile.bio,
        avatar_url=profile.avatar_url,
        city_code=profile.city_code,
        dinner_notifications=profile.dinner_notifications,
        private_dinner_history=profile.private_dinner_history,
        profile_completed=(
            profile.name is not None
            and profile.birth_date is not None
            and profile.meal_price_preference_id is not None
            and profile.dietary_preference_id is not None
            and profile.social_preference_id is not None
        ),
    )


@dataclass(frozen=True, slots=True)
class VerifiedIdentity:
    provider: str
    subject: str
    email: str | None
    encrypted_refresh_token: str | None = None
    is_review: bool = False
    registration_only: bool = False


class RegistrationExpired(Exception):
    pass


class IdentityConflict(Exception):
    pass


REGISTRATION_SECONDS = 3600
REVIEW_TOKEN_PREFIX = "moki_review."


def _is_review_account(user: User | None) -> bool:
    if user is None or user.status != "active" or not user.email or not user.email_verified_at:
        return False
    if settings.review_code_for(user.email) is None or user.profile is None:
        return False
    return (
        user.profile.business_id == settings.app_review_business_id
        and serialize_current_user(user).profile_completed
    )


async def can_register_review_email(db: AsyncSession, email: str) -> bool:
    if settings.registration_code_for(email) is None:
        return False

    # 审核主账号必须仍然有效。已经注册或绑定过的邮箱继续使用真实邮件登录。
    reviewer = await db.scalar(
        select(User)
        .where(User.email == settings.app_review_email.strip().lower())
        .options(selectinload(User.profile))
    )
    if not _is_review_account(reviewer):
        return False
    taken = await db.scalar(select(or_(
        exists().where(User.email == email),
        exists().where(AuthIdentity.provider == "email", AuthIdentity.provider_subject == email),
    )))
    return not taken


async def _find_account(db: AsyncSession, verified: VerifiedIdentity) -> tuple[User | None, AuthIdentity | None]:
    # Apple 稳定标识优先。仅在首次绑定时按已验证的邮箱匹配，不能覆盖已有绑定。
    identity = await db.scalar(
        select(AuthIdentity).where(
            AuthIdentity.provider == verified.provider,
            AuthIdentity.provider_subject == verified.subject,
        )
    )
    if identity is not None:
        match = User.id == identity.user_id
    elif verified.email:
        match = User.email == verified.email
    else:
        return None, None
    user = await db.scalar(
        select(User).where(match).options(selectinload(User.profile)).with_for_update()
    )
    if user is None:
        if identity is not None:
            raise AccountUnavailableError
        return None, None
    if user.status not in {"active", "restricted"}:
        raise AccountUnavailableError
    if identity is None:
        linked = await db.scalar(
            select(AuthIdentity).where(
                AuthIdentity.user_id == user.id, AuthIdentity.provider == verified.provider,
            )
        )
        if linked is not None:
            if linked.provider_subject != verified.subject:
                raise IdentityConflict
            identity = linked
    return user, identity


async def _issue_session(
    db: AsyncSession, user: User, identity: AuthIdentity | None, verified: VerifiedIdentity,
) -> EmailSessionResponse:
    now = datetime.now(UTC)
    if identity is None:
        identity = AuthIdentity(
            user_id=user.id, provider=verified.provider, provider_subject=verified.subject,
            verified_at=now,
        )
        db.add(identity)
    identity.last_authenticated_at = now
    if verified.provider == "apple":
        identity.apple_refresh_token = verified.encrypted_refresh_token
    if verified.email and not user.email:
        user.email = verified.email
    if verified.email and user.email == verified.email and not user.email_verified_at:
        user.email_verified_at = now
    user.last_active_at = now
    if await db.get(UserCoinAccount, user.id) is None:
        db.add(UserCoinAccount(user_id=user.id))
    if verified.is_review:
        token = REVIEW_TOKEN_PREFIX + secrets.token_urlsafe(32)
    else:
        token = generate_auth_token()
    current = await db.scalar(select(AuthSession).where(AuthSession.user_id == user.id))
    if current is None:
        db.add(AuthSession(user_id=user.id, token_hash=hash_auth_token(token)))
    else:
        current.token_hash = hash_auth_token(token)
    await db.flush()
    return EmailSessionResponse(token=token, user=serialize_current_user(user))


async def identify_account(
    db: AsyncSession, redis: Redis, verified: VerifiedIdentity, suggested_name: str | None = None,
) -> EmailSessionResponse | PendingRegistration:
    async with db.begin():
        user, identity = await _find_account(db, verified)
        if verified.registration_only:
            # 发送请求之后账号可能已被注册，固定码不能换取已有账号的登录会话。
            if user is not None or identity is not None or verified.provider != "email":
                raise AccountUnavailableError
            if not verified.email or not await can_register_review_email(db, verified.email):
                raise AccountUnavailableError
        if verified.is_review:
            # 固定码只可登录预先准备好的审核账号，禁止建号、补资料或新增邮箱绑定。
            if verified.provider != "email" or identity is None or not _is_review_account(user):
                raise AccountUnavailableError
            return await _issue_session(db, user, identity, verified)
        if user is not None and user.profile is not None:
            if serialize_current_user(user).profile_completed:
                return await _issue_session(db, user, identity, verified)
            suggested_name = user.profile.name or suggested_name

    # 未完成注册的身份只保留在有时限的 Redis 中，不能作为 Bearer 登录。
    ticket = secrets.token_hex(32)
    key = "moki:registration:" + hash_auth_token(ticket)
    record = {"verified": asdict(verified), "user_id": user.id if user else None}
    await redis.set(key, json.dumps(record), ex=REGISTRATION_SECONDS)
    scope = f"{verified.provider}:{verified.subject}"
    draft_key = hashlib.sha256(scope.encode()).hexdigest()
    if user is not None and user.profile is not None:
        draft_key = f"legacy-{user.profile.business_id}"
    return PendingRegistration(
        registration_token=ticket,
        expires_in_seconds=REGISTRATION_SECONDS,
        draft_key=draft_key,
        suggested_name=suggested_name,
    )


async def finish_registration(
    db: AsyncSession, redis: Redis, ticket: str, profile: ConfirmedProfileRequest,
) -> EmailSessionResponse:
    key = "moki:registration:" + hash_auth_token(ticket)
    raw = await redis.get(key)
    if not raw:
        raise RegistrationExpired
    registration = json.loads(raw)
    verified = VerifiedIdentity(**registration["verified"])
    async with db.begin():
        user, identity = await _find_account(db, verified)
        if verified.registration_only:
            # 录制授权失效后，尚未完成的注册草稿也必须失效。
            if user is not None or identity is not None or verified.provider != "email":
                raise RegistrationExpired
            if not verified.email or not await can_register_review_email(db, verified.email):
                raise RegistrationExpired
        # 其他设备可能已完成注册、切换绑定或删除账号，不可用旧草稿覆盖。
        if (user.id if user else None) != registration["user_id"]:
            raise RegistrationExpired
        if user is None:
            user = User(email=verified.email, profile=Profile())
            db.add(user)
        elif user.profile is None:
            user.profile = Profile(user_id=user.id)
        elif serialize_current_user(user).profile_completed:
            raise RegistrationExpired
        await db.flush()
        await complete_profile_setup(db, user.profile, profile)
        result = await _issue_session(db, user, identity, verified)
        # 校验失败保留注册凭证。并发提交只有一个事务能消费它，其余回滚。
        if not await redis.getdel(key):
            raise RegistrationExpired
    return result


async def find_authenticated_session(
    db: AsyncSession, token: str
) -> AuthenticatedSession | None:
    auth_session = await db.scalar(
        select(AuthSession)
        .where(AuthSession.token_hash == hash_auth_token(token))
        .options(selectinload(AuthSession.user).selectinload(User.profile))
    )
    if auth_session is None:
        return None
    # 审核配置关闭后，审核会话在下次鉴权时失效，普通登录会话不受影响。
    if token.startswith(REVIEW_TOKEN_PREFIX) and not _is_review_account(auth_session.user):
        return None
    return AuthenticatedSession(session=auth_session, user=auth_session.user)
