from dataclasses import dataclass
from datetime import UTC, datetime

from sqlalchemy import delete, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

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
from app.schemas.auth import CurrentUserResponse


@dataclass(frozen=True, slots=True)
class AuthenticatedSession:
    session: AuthSession
    user: User


class AccountUnavailableError(Exception):
    pass


async def delete_account(db: AsyncSession, user: User) -> None:
    now = datetime.now(UTC)
    user_id = user.id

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
        profile_completed=(
            profile.name is not None
            and profile.birth_date is not None
            and profile.meal_price_preference_id is not None
            and profile.dietary_preference_id is not None
            and profile.social_preference_id is not None
        ),
    )


async def create_email_session(db: AsyncSession, email: str) -> tuple[str, User]:
    now = datetime.now(UTC)
    token = generate_auth_token()
    token_hash = hash_auth_token(token)

    async with db.begin():
        identity = await db.scalar(
            select(AuthIdentity)
            .where(
                AuthIdentity.provider == "email",
                AuthIdentity.provider_subject == email,
            )
            .options(selectinload(AuthIdentity.user).selectinload(User.profile))
        )

        if identity is None:
            user = User(
                email=email,
                email_verified_at=now,
                last_active_at=now,
            )
            db.add(user)
            await db.flush()

            identity = AuthIdentity(
                user_id=user.id,
                provider="email",
                provider_subject=email,
                verified_at=now,
                last_authenticated_at=now,
            )
            profile = Profile(user_id=user.id)
            coin_account = UserCoinAccount(user_id=user.id)
            db.add_all((identity, profile, coin_account))
            await db.flush()
            user.profile = profile
        else:
            user = identity.user
            if user.status not in {"active", "restricted"}:
                raise AccountUnavailableError
            identity.last_authenticated_at = now
            user.last_active_at = now
            if user.email_verified_at is None:
                user.email_verified_at = now
            if user.profile is None:
                profile = Profile(user_id=user.id)
                db.add(profile)
                await db.flush()
                user.profile = profile

        existing_session = await db.scalar(
            select(AuthSession).where(AuthSession.user_id == user.id)
        )
        if existing_session is None:
            db.add(AuthSession(user_id=user.id, token_hash=token_hash))
        else:
            existing_session.token_hash = token_hash

    return token, user


async def create_apple_session(
    db: AsyncSession,
    apple_subject: str,
    email: str | None,
    full_name: str | None,
    encrypted_refresh_token: str,
) -> tuple[str, User]:
    now = datetime.now(UTC)
    token = generate_auth_token()
    token_hash = hash_auth_token(token)

    async with db.begin():
        identity = await db.scalar(
            select(AuthIdentity)
            .where(
                AuthIdentity.provider == "apple",
                AuthIdentity.provider_subject == apple_subject,
            )
            .options(selectinload(AuthIdentity.user).selectinload(User.profile))
        )

        if identity is None:
            user = None
            if email is not None:
                user = await db.scalar(
                    select(User)
                    .where(User.email == email)
                    .options(selectinload(User.profile))
                )
            if user is None:
                user = User(
                    email=email,
                    email_verified_at=now if email is not None else None,
                    last_active_at=now,
                )
                db.add(user)
                await db.flush()
            elif user.status not in {"active", "restricted"}:
                raise AccountUnavailableError

            identity = AuthIdentity(
                user_id=user.id,
                provider="apple",
                provider_subject=apple_subject,
                verified_at=now,
                last_authenticated_at=now,
            )
            db.add(identity)
        else:
            user = identity.user
            if user.status not in {"active", "restricted"}:
                raise AccountUnavailableError
            identity.last_authenticated_at = now

        identity.apple_refresh_token = encrypted_refresh_token

        user.last_active_at = now
        if user.email is None and email is not None:
            user.email = email
            user.email_verified_at = now
        if user.profile is None:
            user.profile = Profile(user_id=user.id, name=full_name)
            db.add(user.profile)
        elif user.profile.name is None and full_name is not None:
            user.profile.name = full_name
            user.profile.updated_at = now

        coin_account = await db.get(UserCoinAccount, user.id)
        if coin_account is None:
            db.add(UserCoinAccount(user_id=user.id))

        existing_session = await db.scalar(
            select(AuthSession).where(AuthSession.user_id == user.id)
        )
        if existing_session is None:
            db.add(AuthSession(user_id=user.id, token_hash=token_hash))
        else:
            existing_session.token_hash = token_hash

    return token, user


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
    return AuthenticatedSession(session=auth_session, user=auth_session.user)
