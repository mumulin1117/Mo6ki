"""Seed demo users and profiles.

Revision ID: d3c6a8f2b104
Revises: a91d4e7c620b
Create Date: 2026-10-26
"""

from collections.abc import Sequence

from alembic import op


revision: str = "d3c6a8f2b104"
down_revision: str | None = "a91d4e7c620b"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


DEMO_EMAILS = (
    "lucia.moreno@example.test",
    "diego.santos@example.test",
    "sofia.chen@example.test",
    "mateo.reyes@example.test",
)


def upgrade() -> None:
    op.execute(
        """
        insert into users (email, status, email_verified_at, last_active_at)
        values
            ('lucia.moreno@example.test', 'active', now(), now()),
            ('diego.santos@example.test', 'active', now(), now()),
            ('sofia.chen@example.test', 'active', now(), now()),
            ('mateo.reyes@example.test', 'active', now(), now())
        on conflict (email) do update set
            status = excluded.status,
            email_verified_at = excluded.email_verified_at,
            last_active_at = excluded.last_active_at
        """
    )
    op.execute(
        """
        insert into auth_identities (
            user_id,
            provider,
            provider_subject,
            verified_at,
            last_authenticated_at
        )
        select id, 'email', email::text, now(), now()
        from users
        where email::text in (
            'lucia.moreno@example.test',
            'diego.santos@example.test',
            'sofia.chen@example.test',
            'mateo.reyes@example.test'
        )
        on conflict (provider, provider_subject) do update set
            verified_at = excluded.verified_at,
            last_authenticated_at = excluded.last_authenticated_at
        """
    )
    op.execute(
        """
        with demo_profiles (
            email,
            name,
            birth_date,
            bio,
            avatar_url,
            city_code,
            meal_price_code,
            dietary_code,
            social_code
        ) as (
            values
                (
                    'lucia.moreno@example.test',
                    'Lucía',
                    date '1996-04-18',
                    'Tapas hunter, museum wanderer, and always up for a long dinner.',
                    'https://i.pravatar.cc/300?img=47',
                    'MAD',
                    'usd_25_40',
                    'no_preference',
                    'conversation_starter'
                ),
                (
                    'diego.santos@example.test',
                    'Diego',
                    date '1993-09-07',
                    'Coffee first, live music later. I enjoy meeting people from everywhere.',
                    'https://i.pravatar.cc/300?img=12',
                    'BCN',
                    'usd_15_25',
                    'pescatarian',
                    'balanced'
                ),
                (
                    'sofia.chen@example.test',
                    'Sofía',
                    date '1998-01-26',
                    'Designer, language learner, and enthusiastic street-food explorer.',
                    'https://i.pravatar.cc/300?img=32',
                    'MEX',
                    'usd_25_40',
                    'vegetarian',
                    'warm_up_slowly'
                ),
                (
                    'mateo.reyes@example.test',
                    'Mateo',
                    date '1995-11-12',
                    'Weekend cyclist who knows where to find the best local food.',
                    'https://i.pravatar.cc/300?img=68',
                    'GDL',
                    'usd_40_60',
                    'no_preference',
                    'balanced'
                )
        )
        insert into profiles (
            user_id,
            name,
            birth_date,
            bio,
            avatar_url,
            city_code,
            meal_price_preference_id,
            dietary_preference_id,
            social_preference_id
        )
        select
            users.id,
            demo_profiles.name,
            demo_profiles.birth_date,
            demo_profiles.bio,
            demo_profiles.avatar_url,
            demo_profiles.city_code,
            meal_price_preferences.id,
            dietary_preferences.id,
            social_preferences.id
        from demo_profiles
        join users on users.email::text = demo_profiles.email
        join meal_price_preferences
            on meal_price_preferences.code = demo_profiles.meal_price_code
        join dietary_preferences
            on dietary_preferences.code = demo_profiles.dietary_code
        join social_preferences
            on social_preferences.code = demo_profiles.social_code
        on conflict (user_id) do update set
            name = excluded.name,
            birth_date = excluded.birth_date,
            bio = excluded.bio,
            avatar_url = excluded.avatar_url,
            city_code = excluded.city_code,
            meal_price_preference_id = excluded.meal_price_preference_id,
            dietary_preference_id = excluded.dietary_preference_id,
            social_preference_id = excluded.social_preference_id
        """
    )
    op.execute(
        """
        with demo_languages (email, language_code) as (
            values
                ('lucia.moreno@example.test', 'spanish'),
                ('lucia.moreno@example.test', 'english'),
                ('diego.santos@example.test', 'spanish'),
                ('diego.santos@example.test', 'english'),
                ('sofia.chen@example.test', 'spanish'),
                ('sofia.chen@example.test', 'mandarin'),
                ('sofia.chen@example.test', 'english'),
                ('mateo.reyes@example.test', 'spanish'),
                ('mateo.reyes@example.test', 'english')
        )
        insert into user_languages (user_id, language_id)
        select users.id, languages.id
        from demo_languages
        join users on users.email::text = demo_languages.email
        join languages on languages.code = demo_languages.language_code
        on conflict (user_id, language_id) do nothing
        """
    )
    op.execute(
        """
        with demo_interests (email, interest_code) as (
            values
                ('lucia.moreno@example.test', 'art'),
                ('lucia.moreno@example.test', 'travel'),
                ('lucia.moreno@example.test', 'food'),
                ('diego.santos@example.test', 'coffee'),
                ('diego.santos@example.test', 'music'),
                ('diego.santos@example.test', 'city_walks'),
                ('sofia.chen@example.test', 'design'),
                ('sofia.chen@example.test', 'photography'),
                ('sofia.chen@example.test', 'food'),
                ('mateo.reyes@example.test', 'fitness'),
                ('mateo.reyes@example.test', 'outdoors'),
                ('mateo.reyes@example.test', 'food')
        )
        insert into user_interests (user_id, interest_id)
        select users.id, interests.id
        from demo_interests
        join users on users.email::text = demo_interests.email
        join interests on interests.code = demo_interests.interest_code
        on conflict (user_id, interest_id) do nothing
        """
    )


def downgrade() -> None:
    emails = ", ".join(f"'{email}'" for email in DEMO_EMAILS)
    op.execute(f"delete from users where email::text in ({emails})")
