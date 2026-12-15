"""Add profile preference catalog data and multi-language selections.

Revision ID: 7a3d1f24c9e8
Revises: dbd7b557c7f0
Create Date: 2026-10-24
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "7a3d1f24c9e8"
down_revision: str | None = "dbd7b557c7f0"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


CATALOG_ROWS = {
    "meal_price_preferences": (
        ("usd_15_25", "$15–25", 10),
        ("usd_25_40", "$25–40", 20),
        ("usd_40_60", "$40–60", 30),
    ),
    "dietary_preferences": (
        ("no_preference", "No preference", 10),
        ("vegetarian", "Vegetarian", 20),
        ("vegan", "Vegan", 30),
        ("pescatarian", "Pescatarian", 40),
    ),
    "food_restrictions": (
        ("gluten_free", "Gluten-free", 10),
        ("dairy_free", "Dairy-free", 20),
        ("no_pork", "No pork", 30),
        ("no_beef", "No beef", 40),
        ("no_seafood", "No seafood", 50),
    ),
    "languages": (
        ("english", "English", 10),
        ("spanish", "Spanish", 20),
        ("french", "French", 30),
        ("mandarin", "Mandarin", 40),
        ("german", "German", 50),
        ("italian", "Italian", 60),
        ("portuguese", "Portuguese", 70),
        ("japanese", "Japanese", 80),
        ("korean", "Korean", 90),
        ("arabic", "Arabic", 100),
    ),
    "social_preferences": (
        ("conversation_starter", "I start the conversation", 10),
        ("warm_up_slowly", "I warm up slowly", 20),
        ("balanced", "A little of both", 30),
    ),
}


def upgrade() -> None:
    op.add_column("profiles", sa.Column("food_restriction_notes", sa.Text()))
    op.create_check_constraint(
        "profiles_food_restriction_notes_length_check",
        "profiles",
        "food_restriction_notes is null or char_length(food_restriction_notes) <= 300",
    )

    op.drop_index("profiles_primary_language_id_idx", table_name="profiles")
    op.drop_constraint(
        "profiles_primary_language_id_fkey",
        "profiles",
        type_="foreignkey",
    )
    op.drop_column("profiles", "primary_language_id")

    op.create_table(
        "user_languages",
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("language_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["user_id"], ["users.id"],
            name="user_languages_user_id_fkey", ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["language_id"], ["languages.id"],
            name="user_languages_language_id_fkey", ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint(
            "user_id", "language_id", name="user_languages_pkey"
        ),
    )
    op.create_index(
        "user_languages_language_id_idx", "user_languages", ["language_id"]
    )

    for table_name, rows in CATALOG_ROWS.items():
        values = ", ".join(
            f"('{code}', '{name.replace(chr(39), chr(39) * 2)}', {sort_order})"
            for code, name, sort_order in rows
        )
        op.execute(
            f"insert into {table_name} (code, name, sort_order) values {values} "
            "on conflict (code) do update set "
            "name = excluded.name, sort_order = excluded.sort_order, is_active = true"
        )


def downgrade() -> None:
    op.drop_index("user_languages_language_id_idx", table_name="user_languages")
    op.drop_table("user_languages")

    op.add_column(
        "profiles", sa.Column("primary_language_id", sa.BigInteger())
    )
    op.create_foreign_key(
        "profiles_primary_language_id_fkey",
        "profiles",
        "languages",
        ["primary_language_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_index(
        "profiles_primary_language_id_idx", "profiles", ["primary_language_id"]
    )

    op.drop_constraint(
        "profiles_food_restriction_notes_length_check",
        "profiles",
        type_="check",
    )
    op.drop_column("profiles", "food_restriction_notes")

