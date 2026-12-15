"""Seed future demo plans.

Revision ID: e95d52b9c2f8
Revises: 8b1e4d7a2c90
Create Date: 2026-11-02 15:54:17.420376
"""

from collections.abc import Sequence

from alembic import op


revision: str = "e95d52b9c2f8"
down_revision: str | None = "8b1e4d7a2c90"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


PLAN_PUBLIC_IDS = (
    "3fc5df70-29cf-4db1-891d-e3665f201201",
    "3fc5df70-29cf-4db1-891d-e3665f201202",
    "3fc5df70-29cf-4db1-891d-e3665f201203",
    "3fc5df70-29cf-4db1-891d-e3665f201204",
    "3fc5df70-29cf-4db1-891d-e3665f201205",
    "3fc5df70-29cf-4db1-891d-e3665f201206",
    "3fc5df70-29cf-4db1-891d-e3665f201207",
    "3fc5df70-29cf-4db1-891d-e3665f201208",
    "3fc5df70-29cf-4db1-891d-e3665f201209",
    "3fc5df70-29cf-4db1-891d-e3665f201210",
)


def upgrade() -> None:
    op.execute(
        """
        with seed_plans (
            public_id,
            provider_place_id,
            host_email,
            kind,
            title,
            description,
            cover_image_url,
            starts_after,
            duration,
            capacity,
            estimated_price_min,
            estimated_price_max
        ) as (
            values
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201201'::uuid,
                    'demo-mad-casa-ponzano',
                    'lucia.moreno@example.test',
                    'dinner',
                    'Tapas and new friends',
                    'A relaxed tapas dinner for sharing plates and meeting new people.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    interval '1 day', interval '2 hours 30 minutes',
                    5, 25.00, 40.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201202'::uuid,
                    'demo-mad-cafe-nube',
                    'diego.santos@example.test',
                    'coffee',
                    'Coffee after work',
                    'A casual coffee meetup with easy conversation after the workday.',
                    'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=1200&q=80',
                    interval '2 days', interval '1 hour 30 minutes',
                    4, 8.00, 15.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201203'::uuid,
                    'demo-mad-mercado-san-ildefonso',
                    'sofia.chen@example.test',
                    'dinner',
                    'Street food tasting table',
                    'Try several street-food counters together and swap travel stories.',
                    'https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1200&q=80',
                    interval '3 days', interval '2 hours',
                    6, 20.00, 35.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201204'::uuid,
                    'demo-mad-mesa-verde',
                    'mateo.reyes@example.test',
                    'brunch',
                    'Green table brunch',
                    'A vegetarian-friendly brunch with a small and friendly group.',
                    'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?auto=format&fit=crop&w=1200&q=80',
                    interval '4 days', interval '2 hours',
                    5, 18.00, 30.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201205'::uuid,
                    'demo-mad-casa-ponzano',
                    'diego.santos@example.test',
                    'dinner',
                    'Ponzano dinner conversations',
                    'Dinner for curious people who enjoy food, music, and good conversation.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    interval '5 days', interval '2 hours 30 minutes',
                    6, 30.00, 45.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201206'::uuid,
                    'demo-mad-cafe-nube',
                    'sofia.chen@example.test',
                    'coffee',
                    'Designers coffee circle',
                    'Bring a current idea or project and meet other creative people over coffee.',
                    'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=1200&q=80',
                    interval '6 days', interval '1 hour 30 minutes',
                    5, 8.00, 16.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201207'::uuid,
                    'demo-mad-mercado-san-ildefonso',
                    'mateo.reyes@example.test',
                    'dinner',
                    'Madrid flavors meetup',
                    'Explore Madrid flavors together in a lively market setting.',
                    'https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1200&q=80',
                    interval '7 days', interval '2 hours',
                    6, 22.00, 38.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201208'::uuid,
                    'demo-mad-mesa-verde',
                    'lucia.moreno@example.test',
                    'brunch',
                    'Books over brunch',
                    'A slow brunch for readers who want to exchange recommendations.',
                    'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?auto=format&fit=crop&w=1200&q=80',
                    interval '8 days', interval '2 hours',
                    5, 18.00, 30.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201209'::uuid,
                    'demo-mad-casa-ponzano',
                    'sofia.chen@example.test',
                    'dinner',
                    'Travel stories tapas night',
                    'Share favorite travel memories over a table of classic tapas.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    interval '9 days', interval '2 hours 30 minutes',
                    6, 25.00, 42.00
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201210'::uuid,
                    'demo-mad-cafe-nube',
                    'mateo.reyes@example.test',
                    'coffee',
                    'Weekend coffee explorers',
                    'Meet local explorers and plan the next city walk over coffee.',
                    'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=1200&q=80',
                    interval '10 days', interval '1 hour 30 minutes',
                    5, 8.00, 15.00
                )
        )
        insert into plans (
            public_id, venue_id, host_id, kind, title, description,
            cover_image_url, starts_at, ends_at, capacity, join_policy,
            status, estimated_price_min, estimated_price_max, currency_code
        )
        select
            seed_plans.public_id,
            venues.id,
            users.id,
            seed_plans.kind,
            seed_plans.title,
            seed_plans.description,
            seed_plans.cover_image_url,
            now() + seed_plans.starts_after,
            now() + seed_plans.starts_after + seed_plans.duration,
            seed_plans.capacity,
            'automatic',
            'open',
            seed_plans.estimated_price_min,
            seed_plans.estimated_price_max,
            'EUR'
        from seed_plans
        join venues
            on venues.provider = 'demo'
            and venues.provider_place_id = seed_plans.provider_place_id
        join users on users.email::text = seed_plans.host_email
        on conflict (public_id) do update set
            venue_id = excluded.venue_id,
            host_id = excluded.host_id,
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
        with seed_memberships (public_id, email) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, 'lucia.moreno@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, 'diego.santos@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, 'diego.santos@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, 'sofia.chen@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, 'sofia.chen@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, 'mateo.reyes@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, 'mateo.reyes@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, 'lucia.moreno@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, 'diego.santos@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, 'mateo.reyes@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, 'sofia.chen@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, 'lucia.moreno@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, 'mateo.reyes@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, 'diego.santos@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, 'lucia.moreno@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, 'sofia.chen@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, 'sofia.chen@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, 'diego.santos@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, 'mateo.reyes@example.test'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, 'lucia.moreno@example.test')
        )
        insert into plan_memberships (
            plan_id, user_id, status, decided_at, activated_at
        )
        select plans.id, users.id, 'active', now(), now()
        from seed_memberships
        join plans on plans.public_id = seed_memberships.public_id
        join users on users.email::text = seed_memberships.email
        on conflict (plan_id, user_id) do update set
            status = excluded.status,
            decided_at = excluded.decided_at,
            activated_at = excluded.activated_at
        """
    )
    op.execute(
        """
        with seed_plan_interests (public_id, interest_code) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, 'city_walks'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, 'coffee'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, 'music'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, 'travel'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, 'outdoors'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, 'music'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, 'coffee'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, 'design'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, 'photography'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, 'books'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, 'travel'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, 'food'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, 'coffee'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, 'city_walks')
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
