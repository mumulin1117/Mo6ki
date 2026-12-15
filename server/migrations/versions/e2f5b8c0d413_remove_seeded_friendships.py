"""Remove incorrectly seeded friendship relationships.

Revision ID: e2f5b8c0d413
Revises: d1e4a7b9c302
Create Date: 2026-11-04
"""

from collections.abc import Sequence

from alembic import op


revision: str = "e2f5b8c0d413"
down_revision: str | None = "d1e4a7b9c302"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute(
        """
        with seeded_friendships (first_business_id, second_business_id) as (
            values
                (60000, 60001),
                (60000, 60002),
                (60000, 60003),
                (60001, 60002),
                (60001, 60004)
        ), seeded_user_pairs as (
            select
                least(first_profile.user_id, second_profile.user_id) as user_id,
                greatest(first_profile.user_id, second_profile.user_id) as friend_user_id
            from seeded_friendships
            join profiles as first_profile
                on first_profile.business_id = seeded_friendships.first_business_id
            join profiles as second_profile
                on second_profile.business_id = seeded_friendships.second_business_id
        )
        delete from user_friendships
        using seeded_user_pairs
        where user_friendships.user_id = seeded_user_pairs.user_id
          and user_friendships.friend_user_id = seeded_user_pairs.friend_user_id
        """
    )


def downgrade() -> None:
    pass
