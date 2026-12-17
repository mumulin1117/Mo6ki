from datetime import UTC, datetime
from dataclasses import dataclass

from sqlalchemy import and_, delete, func, insert, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.gift import UserCoinAccount
from app.schemas.profile import ConfirmedProfileRequest
from app.models.identity import (
    DietaryPreference,
    FoodRestriction,
    Interest,
    Language,
    MealPricePreference,
    Profile,
    SocialPreference,
    dietary_preference_translations,
    food_restriction_translations,
    interest_translations,
    language_translations,
    meal_price_preference_translations,
    social_preference_translations,
    user_food_restrictions,
    user_interests,
    user_languages,
)
from app.models.plans import Location, location_translations


class InvalidPreferenceCodesError(Exception):
    pass


@dataclass(frozen=True)
class LocalizedPreferenceOption:
    code: str
    name: str
    description: str | None


@dataclass(frozen=True, slots=True)
class CurrentUserInterestRecord:
    code: str
    name: str
    icon_path: str | None


@dataclass(frozen=True, slots=True)
class CurrentUserProfileRecord:
    city_name: str | None
    balance_coins: int
    interests: list[CurrentUserInterestRecord]


@dataclass(frozen=True, slots=True)
class CurrentProfilePreferencesRecord:
    meal_price_code: str
    dietary_code: str
    food_restriction_codes: list[str]
    food_restriction_notes: str | None
    language_codes: list[str]
    interest_codes: list[str]
    social_code: str


async def get_current_user_profile(
    db: AsyncSession,
    user_id: int,
    locale: str,
) -> CurrentUserProfileRecord:
    localized_city_name = (
        select(
            func.coalesce(
                location_translations.c.city_name,
                Location.city_name,
            )
        )
        .outerjoin(
            location_translations,
            and_(
                location_translations.c.location_id == Location.id,
                location_translations.c.locale == locale,
            ),
        )
        .where(Location.city_code == Profile.city_code)
        .order_by(Location.id)
        .limit(1)
        .correlate(Profile)
        .scalar_subquery()
    )
    summary = (
        await db.execute(
            select(
                localized_city_name.label("city_name"),
                UserCoinAccount.balance_coins,
            )
            .select_from(Profile)
            .outerjoin(
                UserCoinAccount,
                UserCoinAccount.user_id == Profile.user_id,
            )
            .where(Profile.user_id == user_id)
        )
    ).one_or_none()
    if summary is None:
        raise RuntimeError("Authenticated user has no profile")
    interest_rows = (
        await db.execute(
            select(
                Interest.code,
                func.coalesce(interest_translations.c.name, Interest.name),
                Interest.icon_path,
            )
            .join(user_interests, user_interests.c.interest_id == Interest.id)
            .outerjoin(
                interest_translations,
                and_(
                    interest_translations.c.interest_id == Interest.id,
                    interest_translations.c.locale == locale,
                ),
            )
            .where(user_interests.c.user_id == user_id)
            .order_by(Interest.sort_order, Interest.id)
        )
    ).all()
    return CurrentUserProfileRecord(
        city_name=summary.city_name,
        balance_coins=summary.balance_coins or 0,
        interests=[
            CurrentUserInterestRecord(
                code=code,
                name=name,
                icon_path=icon_path,
            )
            for code, name, icon_path in interest_rows
        ],
    )


async def update_current_user_profile(
    db: AsyncSession,
    profile: Profile,
    name: str,
    bio: str | None,
    interest_codes: list[str],
) -> None:
    interests = list(
        await db.scalars(
            select(Interest).where(
                Interest.code.in_(interest_codes),
                Interest.is_active.is_(True),
            )
        )
    )
    if {interest.code for interest in interests} != set(interest_codes):
        raise InvalidPreferenceCodesError

    profile.name = name
    profile.bio = bio
    await db.execute(
        delete(user_interests).where(user_interests.c.user_id == profile.user_id)
    )
    if interests:
        await db.execute(
            insert(user_interests),
            [
                {"user_id": profile.user_id, "interest_id": interest.id}
                for interest in interests
            ],
        )
    await db.commit()


async def update_current_user_avatar(
    db: AsyncSession,
    profile: Profile,
    avatar_url: str,
) -> None:
    profile.avatar_url = avatar_url
    await db.commit()


async def get_current_profile_preferences(
    db: AsyncSession,
    profile: Profile,
) -> CurrentProfilePreferencesRecord:
    meal_price_code = await db.scalar(
        select(MealPricePreference.code).where(
            MealPricePreference.id == profile.meal_price_preference_id
        )
    )
    dietary_code = await db.scalar(
        select(DietaryPreference.code).where(
            DietaryPreference.id == profile.dietary_preference_id
        )
    )
    social_code = await db.scalar(
        select(SocialPreference.code).where(
            SocialPreference.id == profile.social_preference_id
        )
    )
    if meal_price_code is None or dietary_code is None or social_code is None:
        raise RuntimeError("User profile preferences are incomplete")

    restriction_codes = list(
        await db.scalars(
            select(FoodRestriction.code)
            .join(
                user_food_restrictions,
                user_food_restrictions.c.food_restriction_id == FoodRestriction.id,
            )
            .where(user_food_restrictions.c.user_id == profile.user_id)
            .order_by(FoodRestriction.sort_order, FoodRestriction.id)
        )
    )
    language_codes = list(
        await db.scalars(
            select(Language.code)
            .join(user_languages, user_languages.c.language_id == Language.id)
            .where(user_languages.c.user_id == profile.user_id)
            .order_by(Language.sort_order, Language.id)
        )
    )
    interest_codes = list(
        await db.scalars(
            select(Interest.code)
            .join(user_interests, user_interests.c.interest_id == Interest.id)
            .where(user_interests.c.user_id == profile.user_id)
            .order_by(Interest.sort_order, Interest.id)
        )
    )
    return CurrentProfilePreferencesRecord(
        meal_price_code=meal_price_code,
        dietary_code=dietary_code,
        food_restriction_codes=restriction_codes,
        food_restriction_notes=profile.food_restriction_notes,
        language_codes=language_codes,
        interest_codes=interest_codes,
        social_code=social_code,
    )


async def update_current_profile_preferences(
    db: AsyncSession,
    profile: Profile,
    meal_price_code: str,
    dietary_code: str,
    food_restriction_codes: list[str],
    food_restriction_notes: str | None,
    language_codes: list[str],
    interest_codes: list[str],
    social_code: str,
) -> None:
    meal_price = await db.scalar(
        select(MealPricePreference).where(
            MealPricePreference.code == meal_price_code,
            MealPricePreference.is_active.is_(True),
        )
    )
    dietary = await db.scalar(
        select(DietaryPreference).where(
            DietaryPreference.code == dietary_code,
            DietaryPreference.is_active.is_(True),
        )
    )
    social = await db.scalar(
        select(SocialPreference).where(
            SocialPreference.code == social_code,
            SocialPreference.is_active.is_(True),
        )
    )
    restrictions = list(
        await db.scalars(
            select(FoodRestriction).where(
                FoodRestriction.code.in_(food_restriction_codes),
                FoodRestriction.is_active.is_(True),
            )
        )
    )
    languages = list(
        await db.scalars(
            select(Language).where(
                Language.code.in_(language_codes),
                Language.is_active.is_(True),
            )
        )
    )
    interests = list(
        await db.scalars(
            select(Interest).where(
                Interest.code.in_(interest_codes),
                Interest.is_active.is_(True),
            )
        )
    )
    if (
        meal_price is None
        or dietary is None
        or social is None
        or {item.code for item in restrictions} != set(food_restriction_codes)
        or {item.code for item in languages} != set(language_codes)
        or {item.code for item in interests} != set(interest_codes)
    ):
        raise InvalidPreferenceCodesError

    profile.meal_price_preference_id = meal_price.id
    profile.dietary_preference_id = dietary.id
    profile.social_preference_id = social.id
    profile.food_restriction_notes = food_restriction_notes

    association_updates = (
        (user_food_restrictions, "food_restriction_id", restrictions),
        (user_languages, "language_id", languages),
        (user_interests, "interest_id", interests),
    )
    for table, target_column, items in association_updates:
        await db.execute(delete(table).where(table.c.user_id == profile.user_id))
        if items:
            await db.execute(
                insert(table),
                [
                    {"user_id": profile.user_id, target_column: item.id}
                    for item in items
                ],
            )
    await db.commit()


async def list_profile_preference_catalogs(
    db: AsyncSession,
    locale: str,
) -> dict[str, list[LocalizedPreferenceOption]]:
    model_by_key = {
        "meal_price_preferences": (
            MealPricePreference,
            meal_price_preference_translations,
            "meal_price_preference_id",
        ),
        "dietary_preferences": (
            DietaryPreference,
            dietary_preference_translations,
            "dietary_preference_id",
        ),
        "food_restrictions": (
            FoodRestriction,
            food_restriction_translations,
            "food_restriction_id",
        ),
        "languages": (Language, language_translations, "language_id"),
        "social_preferences": (
            SocialPreference,
            social_preference_translations,
            "social_preference_id",
        ),
    }
    result: dict[str, list[LocalizedPreferenceOption]] = {}
    for key, (model, translations, parent_id_column) in model_by_key.items():
        rows = (
            await db.execute(
                select(
                    model.code,
                    func.coalesce(translations.c.name, model.name),
                    func.coalesce(translations.c.description, model.description),
                )
                .outerjoin(
                    translations,
                    and_(
                        translations.c[parent_id_column] == model.id,
                        translations.c.locale == locale,
                    ),
                )
                .where(model.is_active.is_(True))
                .order_by(model.sort_order, model.id)
            )
        ).all()
        result[key] = [
            LocalizedPreferenceOption(
                code=code,
                name=name,
                description=description,
            )
            for code, name, description in rows
        ]
    return result


async def complete_profile_setup(
    db: AsyncSession,
    profile: Profile,
    payload: ConfirmedProfileRequest,
) -> None:
    # 提交事务由调用方负责，避免资料校验失败后留下半个账号。
    interest_codes = payload.interest_codes
    meal_price_code = payload.meal_price_code
    dietary_code = payload.dietary_code
    social_code = payload.social_code
    food_restriction_codes = payload.food_restriction_codes
    language_codes = payload.language_codes
    interests = list(
        await db.scalars(
            select(Interest).where(
                Interest.code.in_(interest_codes),
                Interest.is_active.is_(True),
            )
        )
    )
    meal_price = await db.scalar(
        select(MealPricePreference).where(
            MealPricePreference.code == meal_price_code,
            MealPricePreference.is_active.is_(True),
        )
    )
    dietary = await db.scalar(
        select(DietaryPreference).where(
            DietaryPreference.code == dietary_code,
            DietaryPreference.is_active.is_(True),
        )
    )
    social = await db.scalar(
        select(SocialPreference).where(
            SocialPreference.code == social_code,
            SocialPreference.is_active.is_(True),
        )
    )
    restrictions = list(
        await db.scalars(
            select(FoodRestriction).where(
                FoodRestriction.code.in_(food_restriction_codes),
                FoodRestriction.is_active.is_(True),
            )
        )
    )
    languages = list(
        await db.scalars(
            select(Language).where(
                Language.code.in_(language_codes),
                Language.is_active.is_(True),
            )
        )
    )
    if (
        meal_price is None
        or dietary is None
        or social is None
        or {item.code for item in interests} != set(interest_codes)
        or {item.code for item in restrictions} != set(food_restriction_codes)
        or {item.code for item in languages} != set(language_codes)
    ):
        raise InvalidPreferenceCodesError

    profile.name = payload.name
    profile.birth_date = payload.birth_date
    profile.community_rules_version = payload.rules_version
    profile.community_rules_accepted_at = datetime.now(UTC)
    profile.meal_price_preference_id = meal_price.id
    profile.dietary_preference_id = dietary.id
    profile.social_preference_id = social.id
    profile.food_restriction_notes = payload.food_restriction_notes

    await db.execute(
        delete(user_interests).where(user_interests.c.user_id == profile.user_id)
    )
    if interests:
        await db.execute(
            insert(user_interests),
            [
                {"user_id": profile.user_id, "interest_id": item.id}
                for item in interests
            ],
        )

    await db.execute(
        delete(user_food_restrictions).where(
            user_food_restrictions.c.user_id == profile.user_id
        )
    )
    if restrictions:
        await db.execute(
            insert(user_food_restrictions),
            [
                {
                    "user_id": profile.user_id,
                    "food_restriction_id": item.id,
                }
                for item in restrictions
            ],
        )

    await db.execute(
        delete(user_languages).where(user_languages.c.user_id == profile.user_id)
    )
    await db.execute(
        insert(user_languages),
        [
            {"user_id": profile.user_id, "language_id": item.id}
            for item in languages
        ],
    )
    await db.flush()
