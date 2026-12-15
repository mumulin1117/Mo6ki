"""Expand user profiles with preference dictionaries.

Revision ID: bc7d0be9002a
Revises: 0001_identity
Create Date: 2026-10-23
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "bc7d0be9002a"
down_revision: str | None = "0001_identity"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


LOOKUP_TABLES = (
    "interests",
    "meal_price_preferences",
    "dietary_preferences",
    "food_restrictions",
    "languages",
    "social_preferences",
)


def _create_lookup_table(table_name: str) -> None:
    op.create_table(
        table_name,
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
        ),
        sa.Column("code", sa.Text(), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("description", sa.Text()),
        sa.Column(
            "sort_order",
            sa.Integer(),
            server_default=sa.text("0"),
            nullable=False,
        ),
        sa.Column(
            "is_active",
            sa.Boolean(),
            server_default=sa.text("true"),
            nullable=False,
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.UniqueConstraint("code", name=f"{table_name}_code_key"),
        sa.CheckConstraint(
            "code = lower(btrim(code)) and "
            "code ~ '^[a-z0-9][a-z0-9_-]{0,49}$'",
            name=f"{table_name}_code_format_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name=f"{table_name}_name_length_check",
        ),
        sa.CheckConstraint(
            "description is null or char_length(description) <= 500",
            name=f"{table_name}_description_length_check",
        ),
        sa.CheckConstraint(
            "sort_order >= 0",
            name=f"{table_name}_sort_order_check",
        ),
    )


def upgrade() -> None:
    for table_name in LOOKUP_TABLES:
        _create_lookup_table(table_name)
        op.execute(
            f"create trigger {table_name}_set_updated_at "
            f"before update on {table_name} "
            "for each row execute function set_updated_at()"
        )

    op.drop_constraint(
        "profiles_display_name_length_check",
        "profiles",
        type_="check",
    )
    op.alter_column("profiles", "display_name", new_column_name="name")
    op.create_check_constraint(
        "profiles_name_length_check",
        "profiles",
        "name is null or char_length(btrim(name)) between 1 and 50",
    )
    op.add_column("profiles", sa.Column("birth_date", sa.Date()))
    op.add_column(
        "profiles",
        sa.Column("meal_price_preference_id", sa.BigInteger()),
    )
    op.add_column(
        "profiles",
        sa.Column("dietary_preference_id", sa.BigInteger()),
    )
    op.add_column(
        "profiles",
        sa.Column("primary_language_id", sa.BigInteger()),
    )
    op.add_column(
        "profiles",
        sa.Column("social_preference_id", sa.BigInteger()),
    )

    profile_foreign_keys = (
        (
            "profiles_meal_price_preference_id_fkey",
            "meal_price_preference_id",
            "meal_price_preferences",
        ),
        (
            "profiles_dietary_preference_id_fkey",
            "dietary_preference_id",
            "dietary_preferences",
        ),
        (
            "profiles_primary_language_id_fkey",
            "primary_language_id",
            "languages",
        ),
        (
            "profiles_social_preference_id_fkey",
            "social_preference_id",
            "social_preferences",
        ),
    )
    for constraint_name, column_name, target_table in profile_foreign_keys:
        op.create_foreign_key(
            constraint_name,
            "profiles",
            target_table,
            [column_name],
            ["id"],
            ondelete="RESTRICT",
        )
        op.create_index(
            f"profiles_{column_name}_idx",
            "profiles",
            [column_name],
        )

    op.create_table(
        "user_interests",
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("interest_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="user_interests_user_id_fkey",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["interest_id"],
            ["interests.id"],
            name="user_interests_interest_id_fkey",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint(
            "user_id",
            "interest_id",
            name="user_interests_pkey",
        ),
    )
    op.create_index(
        "user_interests_interest_id_idx",
        "user_interests",
        ["interest_id"],
    )

    op.create_table(
        "user_food_restrictions",
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("food_restriction_id", sa.BigInteger(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="user_food_restrictions_user_id_fkey",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["food_restriction_id"],
            ["food_restrictions.id"],
            name="user_food_restrictions_food_restriction_id_fkey",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint(
            "user_id",
            "food_restriction_id",
            name="user_food_restrictions_pkey",
        ),
    )
    op.create_index(
        "user_food_restrictions_food_restriction_id_idx",
        "user_food_restrictions",
        ["food_restriction_id"],
    )


def downgrade() -> None:
    op.drop_index(
        "user_food_restrictions_food_restriction_id_idx",
        table_name="user_food_restrictions",
    )
    op.drop_table("user_food_restrictions")
    op.drop_index(
        "user_interests_interest_id_idx",
        table_name="user_interests",
    )
    op.drop_table("user_interests")

    profile_foreign_keys = (
        ("social_preference_id", "profiles_social_preference_id_fkey"),
        ("primary_language_id", "profiles_primary_language_id_fkey"),
        ("dietary_preference_id", "profiles_dietary_preference_id_fkey"),
        (
            "meal_price_preference_id",
            "profiles_meal_price_preference_id_fkey",
        ),
    )
    for column_name, constraint_name in profile_foreign_keys:
        op.drop_index(f"profiles_{column_name}_idx", table_name="profiles")
        op.drop_constraint(
            constraint_name,
            "profiles",
            type_="foreignkey",
        )
        op.drop_column("profiles", column_name)

    op.drop_column("profiles", "birth_date")
    op.drop_constraint("profiles_name_length_check", "profiles", type_="check")
    op.alter_column("profiles", "name", new_column_name="display_name")
    op.create_check_constraint(
        "profiles_display_name_length_check",
        "profiles",
        "display_name is null or char_length(display_name) between 1 and 50",
    )

    for table_name in reversed(LOOKUP_TABLES):
        op.drop_table(table_name)
