"""Schedule demo plans by month.

Revision ID: 8043555ee8a5
Revises: e95d52b9c2f8
Create Date: 2026-11-02 16:12:20.759159
"""

from collections.abc import Sequence

from alembic import op


revision: str = "8043555ee8a5"
down_revision: str | None = "e95d52b9c2f8"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute(
        """
        with schedule (public_id, starts_after) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, interval '1 month'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, interval '2 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, interval '3 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, interval '4 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, interval '5 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, interval '6 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, interval '7 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, interval '8 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, interval '9 months'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, interval '10 months')
        ),
        current_plans as (
            select
                plans.id,
                plans.ends_at - plans.starts_at as duration,
                schedule.starts_after
            from plans
            join schedule on schedule.public_id = plans.public_id
        )
        update plans
        set
            starts_at = now() + current_plans.starts_after,
            ends_at = now() + current_plans.starts_after + current_plans.duration
        from current_plans
        where plans.id = current_plans.id
        """
    )


def downgrade() -> None:
    op.execute(
        """
        with schedule (public_id, starts_after) as (
            values
                ('3fc5df70-29cf-4db1-891d-e3665f201201'::uuid, interval '1 day'),
                ('3fc5df70-29cf-4db1-891d-e3665f201202'::uuid, interval '2 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201203'::uuid, interval '3 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201204'::uuid, interval '4 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201205'::uuid, interval '5 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201206'::uuid, interval '6 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201207'::uuid, interval '7 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201208'::uuid, interval '8 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201209'::uuid, interval '9 days'),
                ('3fc5df70-29cf-4db1-891d-e3665f201210'::uuid, interval '10 days')
        ),
        current_plans as (
            select
                plans.id,
                plans.ends_at - plans.starts_at as duration,
                schedule.starts_after
            from plans
            join schedule on schedule.public_id = plans.public_id
        )
        update plans
        set
            starts_at = now() + current_plans.starts_after,
            ends_at = now() + current_plans.starts_after + current_plans.duration
        from current_plans
        where plans.id = current_plans.id
        """
    )
