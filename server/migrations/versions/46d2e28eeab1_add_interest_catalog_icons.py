"""Add icon asset names and populate the interest catalog.

Revision ID: 46d2e28eeab1
Revises: 5d8207272236
Create Date: 2026-10-23 17:39:48.692723
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "46d2e28eeab1"
down_revision: str | None = "5d8207272236"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


INTERESTS = (
    ("food", "Food", "interest_food", 10),
    ("spicy_food", "Spicy food", "interest_spicy_food", 20),
    ("coffee", "Coffee", "interest_coffee", 30),
    ("travel", "Travel", "interest_travel", 40),
    ("photography", "Photography", "interest_photography", 50),
    ("city_walks", "City walks", "interest_city_walks", 60),
    ("art", "Art", "interest_art", 70),
    ("music", "Music", "interest_music", 80),
    ("film", "Film", "interest_film", 90),
    ("books", "Books", "interest_books", 100),
    ("technology", "Technology", "interest_technology", 110),
    ("fitness", "Fitness", "interest_fitness", 120),
    ("outdoors", "Outdoors", "interest_outdoors", 130),
    ("ramen", "Ramen", "interest_ramen", 140),
    ("design", "Design", "interest_design", 150),
    ("running", "Running", "interest_running", 160),
    ("italian", "Italian", "interest_italian", 170),
)


def upgrade() -> None:
    op.add_column(
        "interests",
        sa.Column(
            "icon_name",
            sa.Text(),
            nullable=True,
            comment="Bundled client asset name for the interest icon.",
        ),
    )
    op.create_check_constraint(
        "interests_icon_name_format_check",
        "interests",
        "icon_name is null or "
        "(char_length(icon_name) between 1 and 100 and "
        "icon_name ~ '^[a-z0-9][a-z0-9_]{0,99}$')",
    )

    values_sql = ",\n".join(
        f"('{code}', '{name}', '{icon_name}', {sort_order})"
        for code, name, icon_name, sort_order in INTERESTS
    )
    op.execute(
        sa.text(
            f"""
            insert into interests (code, name, icon_name, sort_order)
            values
                {values_sql}
            on conflict (code) do update
            set name = excluded.name,
                icon_name = excluded.icon_name,
                sort_order = excluded.sort_order,
                is_active = true
            """
        )
    )


def downgrade() -> None:
    op.drop_constraint(
        "interests_icon_name_format_check",
        "interests",
        type_="check",
    )
    op.drop_column("interests", "icon_name")
