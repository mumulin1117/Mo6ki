"""Seed demo plans covering multiple lifecycle states.

Revision ID: b4c7d2e9f105
Revises: 8043555ee8a5
Create Date: 2026-11-04
"""

from collections.abc import Sequence

from alembic import op


revision: str = "b4c7d2e9f105"
down_revision: str | None = "8043555ee8a5"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


PLAN_PUBLIC_IDS = (
    "3fc5df70-29cf-4db1-891d-e3665f201301",
    "3fc5df70-29cf-4db1-891d-e3665f201302",
    "3fc5df70-29cf-4db1-891d-e3665f201303",
    "3fc5df70-29cf-4db1-891d-e3665f201304",
    "3fc5df70-29cf-4db1-891d-e3665f201305",
    "3fc5df70-29cf-4db1-891d-e3665f201306",
    "3fc5df70-29cf-4db1-891d-e3665f201307",
)


def upgrade() -> None:
    op.execute(
        """
        with seed_plans (
            public_id,
            provider_place_id,
            host_email,
            title,
            description,
            cover_image_url,
            starts_at,
            duration,
            capacity,
            status,
            restaurant_booked_at
        ) as (
            values
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201301'::uuid,
                    'demo-mad-casa-ponzano',
                    'lucia.moreno@example.test',
                    'Open table · Matching',
                    'An open dinner with one seat still available.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    now() + interval '1 month',
                    interval '2 hours 30 minutes',
                    6,
                    'open',
                    null::timestamptz
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201302'::uuid,
                    'demo-mad-cafe-nube',
                    'diego.santos@example.test',
                    'Coffee invitation',
                    'A pending invitation that still needs a reply.',
                    'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=1200&q=80',
                    now() + interval '2 months',
                    interval '1 hour 30 minutes',
                    6,
                    'open',
                    null::timestamptz
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201303'::uuid,
                    'demo-mad-mercado-san-ildefonso',
                    'sofia.chen@example.test',
                    'Confirmed street-food dinner',
                    'The table is full and confirmed; attendance still needs confirmation.',
                    'https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1200&q=80',
                    now() + interval '3 months',
                    interval '2 hours',
                    6,
                    'confirmed',
                    now()
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201304'::uuid,
                    'demo-mad-mesa-verde',
                    'mateo.reyes@example.test',
                    'Attendance confirmed brunch',
                    'Everyone has confirmed attendance for this upcoming brunch.',
                    'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?auto=format&fit=crop&w=1200&q=80',
                    now() + interval '4 months',
                    interval '2 hours',
                    6,
                    'confirmed',
                    now()
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201305'::uuid,
                    'demo-mad-casa-ponzano',
                    'diego.santos@example.test',
                    'Dinner in progress',
                    'A dinner currently in progress with guests checked in.',
                    'https://images.unsplash.com/photo-1515003197210-e0cd71810b5f?auto=format&fit=crop&w=1200&q=80',
                    now() - interval '30 minutes',
                    interval '2 hours 30 minutes',
                    6,
                    'in_progress',
                    now() - interval '1 day'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201306'::uuid,
                    'demo-mad-mercado-san-ildefonso',
                    'sofia.chen@example.test',
                    'Completed tasting night',
                    'A completed dinner available in the Past tab.',
                    'https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1200&q=80',
                    now() - interval '1 month',
                    interval '2 hours',
                    6,
                    'completed',
                    now() - interval '1 month 2 days'
                ),
                (
                    '3fc5df70-29cf-4db1-891d-e3665f201307'::uuid,
                    'demo-mad-mesa-verde',
                    'mateo.reyes@example.test',
                    'Cancelled green-table dinner',
                    'A cancelled dinner available in the Past tab.',
                    'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?auto=format&fit=crop&w=1200&q=80',
                    now() + interval '5 months',
                    interval '2 hours',
                    6,
                    'cancelled',
                    null::timestamptz
                )
        )
        insert into plans (
            public_id,
            venue_id,
            host_id,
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
            currency_code,
            restaurant_booked_at
        )
        select
            seed_plans.public_id,
            venues.id,
            users.id,
            'dinner',
            seed_plans.title,
            seed_plans.description,
            seed_plans.cover_image_url,
            seed_plans.starts_at,
            seed_plans.starts_at + seed_plans.duration,
            seed_plans.capacity,
            'automatic',
            seed_plans.status,
            20.00,
            40.00,
            'EUR',
            seed_plans.restaurant_booked_at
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
            currency_code = excluded.currency_code,
            restaurant_booked_at = excluded.restaurant_booked_at
        """
    )
    op.execute(
        """
        with seed_memberships (
            public_id,
            email,
            membership_status,
            attendance_confirmed,
            checked_in
        ) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'lucia.moreno@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'diego.santos@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'sofia.chen@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'mateo.reyes@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'zzm@test.com', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201301'::uuid, 'mo6ki@mail.com', 'active', false, false),

                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'diego.santos@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'lucia.moreno@example.test', 'pending', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'sofia.chen@example.test', 'pending', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'mateo.reyes@example.test', 'pending', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'zzm@test.com', 'pending', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201302'::uuid, 'mo6ki@mail.com', 'pending', false, false),

                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'lucia.moreno@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'diego.santos@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'sofia.chen@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'mateo.reyes@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'zzm@test.com', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201303'::uuid, 'mo6ki@mail.com', 'active', false, false),

                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'lucia.moreno@example.test', 'active', true, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'diego.santos@example.test', 'active', true, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'sofia.chen@example.test', 'active', true, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'mateo.reyes@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'zzm@test.com', 'active', true, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201304'::uuid, 'mo6ki@mail.com', 'active', true, false),

                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'lucia.moreno@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'diego.santos@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'sofia.chen@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'mateo.reyes@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'zzm@test.com', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201305'::uuid, 'mo6ki@mail.com', 'active', true, true),

                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'lucia.moreno@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'diego.santos@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'sofia.chen@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'mateo.reyes@example.test', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'zzm@test.com', 'active', true, true),
                ('3fc5df70-29cf-4db1-891d-e3665f201306'::uuid, 'mo6ki@mail.com', 'active', true, true),

                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'lucia.moreno@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'diego.santos@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'sofia.chen@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'mateo.reyes@example.test', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'zzm@test.com', 'active', false, false),
                ('3fc5df70-29cf-4db1-891d-e3665f201307'::uuid, 'mo6ki@mail.com', 'active', false, false)
        )
        insert into plan_memberships (
            plan_id,
            user_id,
            status,
            decided_at,
            activated_at,
            attendance_confirmed_at,
            checked_in_at
        )
        select
            plans.id,
            users.id,
            seed_memberships.membership_status,
            case
                when seed_memberships.membership_status = 'active' then now()
                else null
            end,
            case
                when seed_memberships.membership_status = 'active' then now()
                else null
            end,
            case when seed_memberships.attendance_confirmed then now() else null end,
            case when seed_memberships.checked_in then now() else null end
        from seed_memberships
        join plans on plans.public_id = seed_memberships.public_id
        join users on users.email::text = seed_memberships.email
        on conflict (plan_id, user_id) do update set
            status = excluded.status,
            decided_at = excluded.decided_at,
            activated_at = excluded.activated_at,
            attendance_confirmed_at = excluded.attendance_confirmed_at,
            checked_in_at = excluded.checked_in_at
        """
    )


def downgrade() -> None:
    public_ids = ", ".join(f"'{public_id}'::uuid" for public_id in PLAN_PUBLIC_IDS)
    op.execute(f"delete from plans where public_id in ({public_ids})")
