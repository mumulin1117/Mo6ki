"""Serve interest icons from the backend.

Revision ID: dbd7b557c7f0
Revises: 46d2e28eeab1
Create Date: 2026-10-24 15:04:38.952475
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "dbd7b557c7f0"
down_revision: str | None = "46d2e28eeab1"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


ICON_PATHS = (
    ("food", "food.png"),
    ("spicy_food", "spicy_food.png"),
    ("coffee", "coffee.png"),
    ("travel", "travel.png"),
    ("photography", "photography.png"),
    ("city_walks", "city_walks.png"),
    ("art", "art.png"),
    ("music", "music.png"),
    ("film", "film.png"),
    ("books", "books.png"),
    ("technology", "technology.png"),
    ("fitness", "fitness.png"),
    ("outdoors", "outdoors.png"),
    ("ramen", "ramen.png"),
    ("design", "design.png"),
    ("running", "running.png"),
    ("italian", "italian.png"),
)


def upgrade() -> None:
    op.drop_constraint(
        "interests_icon_name_format_check",
        "interests",
        type_="check",
    )
    op.alter_column(
        "interests",
        "icon_name",
        new_column_name="icon_path",
        existing_type=sa.Text(),
        existing_nullable=True,
        comment="Server-hosted icon filename resolved to a URL by the API.",
    )
    interest_values = ",\n".join(
        f"('{code}', '{icon_path}')" for code, icon_path in ICON_PATHS
    )
    op.execute(
        sa.text(
            f"""
            update interests as interest
            set icon_path = catalog.icon_path
            from (values
                {interest_values}
            ) as catalog(code, icon_path)
            where interest.code = catalog.code
            """
        )
    )
    op.execute(
        sa.text(
            """
            update interests
            set icon_path = null
            where icon_path is not null
              and icon_path !~ '^[a-z0-9][a-z0-9_-]{0,49}\\.png$'
            """
        )
    )
    op.create_check_constraint(
        "interests_icon_path_format_check",
        "interests",
        "icon_path is null or "
        "(char_length(icon_path) between 1 and 100 and "
        "icon_path ~ '^[a-z0-9][a-z0-9_-]{0,49}\\.png$')",
    )


def downgrade() -> None:
    op.drop_constraint(
        "interests_icon_path_format_check",
        "interests",
        type_="check",
    )
    op.alter_column(
        "interests",
        "icon_path",
        new_column_name="icon_name",
        existing_type=sa.Text(),
        existing_nullable=True,
        comment="Bundled client asset name for the interest icon.",
    )
    op.execute(
        sa.text(
            """
            update interests
            set icon_name = 'interest_' || code
            where code in (
                'food', 'spicy_food', 'coffee', 'travel', 'photography',
                'city_walks', 'art', 'music', 'film', 'books', 'technology',
                'fitness', 'outdoors', 'ramen', 'design', 'running', 'italian'
            )
            """
        )
    )
    op.execute(
        sa.text(
            """
            update interests
            set icon_name = null
            where icon_name is not null
              and icon_name !~ '^[a-z0-9][a-z0-9_]{0,99}$'
            """
        )
    )
    op.create_check_constraint(
        "interests_icon_name_format_check",
        "interests",
        "icon_name is null or "
        "(char_length(icon_name) between 1 and 100 and "
        "icon_name ~ '^[a-z0-9][a-z0-9_]{0,99}$')",
    )
