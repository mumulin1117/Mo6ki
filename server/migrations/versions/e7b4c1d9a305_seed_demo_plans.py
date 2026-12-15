"""Seed demo discovery plans.

Revision ID: e7b4c1d9a305
Revises: d3c6a8f2b104
Create Date: 2026-10-26
"""

from collections.abc import Sequence

from alembic import op


revision: str = "e7b4c1d9a305"
down_revision: str | None = "d3c6a8f2b104"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


PLAN_PUBLIC_IDS = (
    "3fc5df70-29cf-4db1-891d-e3665f201101",
    "3fc5df70-29cf-4db1-891d-e3665f201102",
    "3fc5df70-29cf-4db1-891d-e3665f201103",
    "3fc5df70-29cf-4db1-891d-e3665f201104",
)


def upgrade() -> None:
    op.execute(
        """
        with seed_locations (
            country_code,
            city_code,
            city_name,
            area_name,
            address
        ) as (
            values
                ('ES', 'MAD', 'Madrid', 'Chamberí', 'Calle de Ponzano 12'),
                ('ES', 'MAD', 'Madrid', 'Malasaña', 'Calle del Pez 20'),
                ('ES', 'MAD', 'Madrid', 'Chueca', 'Calle de Fuencarral 57'),
                ('ES', 'MAD', 'Madrid', 'La Latina', 'Calle de la Cava Baja 30')
        )
        insert into locations (
            country_code,
            city_code,
            city_name,
            area_name,
            address
        )
        select
            country_code,
            city_code,
            city_name,
            area_name,
            address
        from seed_locations
        """
    )
    op.execute(
        """
        with seed_translations (address, locale, city_name, area_name) as (
            values
                ('Calle de Ponzano 12', 'en', 'Madrid', 'Chamberí'),
                ('Calle de Ponzano 12', 'zh-Hans', '马德里', '钱贝里'),
                ('Calle del Pez 20', 'en', 'Madrid', 'Malasaña'),
                ('Calle del Pez 20', 'zh-Hans', '马德里', '马拉萨尼亚'),
                ('Calle de Fuencarral 57', 'en', 'Madrid', 'Chueca'),
                ('Calle de Fuencarral 57', 'zh-Hans', '马德里', '丘埃卡'),
                ('Calle de la Cava Baja 30', 'en', 'Madrid', 'La Latina'),
                ('Calle de la Cava Baja 30', 'zh-Hans', '马德里', '拉拉蒂纳')
        )
        insert into location_translations (
            location_id,
            locale,
            city_name,
            area_name
        )
        select
            locations.id,
            seed_translations.locale,
            seed_translations.city_name,
            seed_translations.area_name
        from seed_translations
        join locations
            on locations.country_code = 'ES'
            and locations.city_code = 'MAD'
            and locations.address = seed_translations.address
        on conflict (location_id, locale) do update set
            city_name = excluded.city_name,
            area_name = excluded.area_name
        """
    )
    op.execute(
        """
        with seed_venues (provider_place_id, name, address) as (
            values
                ('demo-mad-casa-ponzano', 'Casa Ponzano', 'Calle de Ponzano 12'),
                ('demo-mad-cafe-nube', 'Café Nube', 'Calle del Pez 20'),
                (
                    'demo-mad-mercado-san-ildefonso',
                    'Mercado de San Ildefonso',
                    'Calle de Fuencarral 57'
                ),
                ('demo-mad-mesa-verde', 'La Mesa Verde', 'Calle de la Cava Baja 30')
        )
        insert into venues (provider, provider_place_id, name, location_id)
        select 'demo', seed_venues.provider_place_id, seed_venues.name, locations.id
        from seed_venues
        join locations
            on locations.country_code = 'ES'
            and locations.city_code = 'MAD'
            and locations.address = seed_venues.address
        on conflict (provider, provider_place_id) do update set
            name = excluded.name,
            location_id = excluded.location_id
        """
    )
    op.execute(
        """
        with seed_plans (
            public_id,
            provider_place_id,
            kind,
            title,
            description,
            cover_image_url,
            starts_after,
            duration,
            capacity,
            join_policy,
            estimated_price_min,
            estimated_price_max
        ) as (
            values
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201101'::uuid,
                    'demo-mad-casa-ponzano',
                    'dinner',
                    'Tapas night in Chamberí',
                    'Share classic tapas, good conversation, and a relaxed evening in Madrid.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    interval '2 days',
                    interval '2 hours 30 minutes',
                    5,
                    'automatic',
                    25.00,
                    40.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201102'::uuid,
                    'demo-mad-cafe-nube',
                    'coffee',
                    'Coffee and creative stories',
                    'An easy afternoon coffee for designers, travelers, and curious minds.',
                    'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=1200&q=80',
                    interval '4 days',
                    interval '1 hour 30 minutes',
                    4,
                    'automatic',
                    8.00,
                    15.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201103'::uuid,
                    'demo-mad-mercado-san-ildefonso',
                    'dinner',
                    'Street food around one table',
                    'Try a few different kitchens and meet new people without a formal dinner.',
                    'https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1200&q=80',
                    interval '6 days',
                    interval '2 hours',
                    6,
                    'approval',
                    20.00,
                    35.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201104'::uuid,
                    'demo-mad-mesa-verde',
                    'brunch',
                    'Slow Sunday brunch',
                    'A vegetarian-friendly brunch with a small group and plenty of time to chat.',
                    'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?auto=format&fit=crop&w=1200&q=80',
                    interval '8 days',
                    interval '2 hours',
                    5,
                    'approval',
                    18.00,
                    30.00
                )
        )
        insert into plans (
            public_id,
            venue_id,
            kind,
            title,
            description,
            cover_image_url,
            starts_at,
            ends_at,
            capacity,
            join_policy,
            status,
            estimated_price_min,
            estimated_price_max,
            currency_code
        )
        select
            seed_plans.public_id,
            venues.id,
            seed_plans.kind,
            seed_plans.title,
            seed_plans.description,
            seed_plans.cover_image_url,
            now() + seed_plans.starts_after,
            now() + seed_plans.starts_after + seed_plans.duration,
            seed_plans.capacity,
            seed_plans.join_policy,
            'open',
            seed_plans.estimated_price_min,
            seed_plans.estimated_price_max,
            'EUR'
        from seed_plans
        join venues
            on venues.provider = 'demo'
            and venues.provider_place_id = seed_plans.provider_place_id
        on conflict (public_id) do update set
            venue_id = excluded.venue_id,
            kind = excluded.kind,
            title = excluded.title,
            description = excluded.description,
            cover_image_url = excluded.cover_image_url,
            starts_at = excluded.starts_at,
            ends_at = excluded.ends_at,
            capacity = excluded.capacity,
            join_policy = excluded.join_policy,
            status = excluded.status,
            estimated_price_min = excluded.estimated_price_min,
            estimated_price_max = excluded.estimated_price_max,
            currency_code = excluded.currency_code
        """
    )
    op.execute(
        """
        with seed_memberships (public_id, email, role) as (
            values
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201101'::uuid,
                    'lucia.moreno@example.test',
                    'host'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201101'::uuid,
                    'diego.santos@example.test',
                    'participant'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201102'::uuid,
                    'diego.santos@example.test',
                    'host'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201102'::uuid,
                    'sofia.chen@example.test',
                    'participant'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201103'::uuid,
                    'sofia.chen@example.test',
                    'host'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201103'::uuid,
                    'mateo.reyes@example.test',
                    'participant'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201103'::uuid,
                    'lucia.moreno@example.test',
                    'participant'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201104'::uuid,
                    'mateo.reyes@example.test',
                    'host'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201104'::uuid,
                    'lucia.moreno@example.test',
                    'participant'
                )
        )
        insert into plan_memberships (
            plan_id,
            user_id,
            role,
            status,
            decided_at,
            activated_at
        )
        select plans.id, users.id, seed_memberships.role, 'active', now(), now()
        from seed_memberships
        join plans on plans.public_id = seed_memberships.public_id
        join users on users.email::text = seed_memberships.email
        on conflict (plan_id, user_id) do update set
            role = excluded.role,
            status = excluded.status,
            decided_at = excluded.decided_at,
            activated_at = excluded.activated_at
        """
    )
    op.execute(
        """
        with seed_plan_interests (public_id, interest_code) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201101'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201101'::uuid, 'city_walks'),
                ('3fc5df70-29cf-4db1-891d-e3665f201102'::uuid, 'coffee'),
                ('3fc5df70-29cf-4db1-891d-e3665f201102'::uuid, 'design'),
                ('3fc5df70-29cf-4db1-891d-e3665f201103'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201103'::uuid, 'travel'),
                ('3fc5df70-29cf-4db1-891d-e3665f201104'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201104'::uuid, 'books')
        )
        insert into plan_interests (plan_id, interest_id)
        select plans.id, interests.id
        from seed_plan_interests
        join plans on plans.public_id = seed_plan_interests.public_id
        join interests on interests.code = seed_plan_interests.interest_code
        on conflict (plan_id, interest_id) do nothing
        """
    )


def downgrade() -> None:
    public_ids = ", ".join(f"'{public_id}'::uuid" for public_id in PLAN_PUBLIC_IDS)
    op.execute(f"delete from plans where public_id in ({public_ids})")
    op.execute("delete from venues where provider = 'demo'")
    op.execute(
        """
        delete from locations
        where country_code = 'ES'
            and city_code = 'MAD'
            and address in (
                'Calle de Ponzano 12',
                'Calle del Pez 20',
                'Calle de Fuencarral 57',
                'Calle de la Cava Baja 30'
            )
            and not exists (
                select 1
                from venues
                where venues.location_id = locations.id
            )
        """
    )
