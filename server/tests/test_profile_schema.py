from sqlalchemy.orm import configure_mappers

from app import models  # noqa: F401
from app.db.base import Base


def _foreign_key(table_name: str, column_name: str):
    column = Base.metadata.tables[table_name].c[column_name]
    assert len(column.foreign_keys) == 1
    return next(iter(column.foreign_keys))


def _is_indexed(table_name: str, column_name: str) -> bool:
    table = Base.metadata.tables[table_name]
    if column_name in [column.name for column in table.primary_key.columns]:
        return True
    return any(
        column_name in [column.name for column in index.columns]
        for index in table.indexes
    )


def test_profile_uses_shared_user_primary_key() -> None:
    configure_mappers()
    profiles = Base.metadata.tables["profiles"]

    assert [column.name for column in profiles.primary_key.columns] == ["user_id"]
    user_fk = _foreign_key("profiles", "user_id")
    assert user_fk.target_fullname == "users.id"
    assert user_fk.ondelete == "CASCADE"
    assert "profile_id" not in Base.metadata.tables["users"].c


def test_profile_stores_avatar_as_url() -> None:
    profiles = Base.metadata.tables["profiles"]

    assert "avatar_url" in profiles.c
    assert "avatar_key" not in profiles.c
    assert "profiles_avatar_url_format_check" in {
        constraint.name for constraint in profiles.constraints
    }


def test_public_business_id_belongs_to_profile() -> None:
    users = Base.metadata.tables["users"]
    profiles = Base.metadata.tables["profiles"]

    assert "business_id" not in users.c
    assert "business_id" in profiles.c
    assert profiles.c.business_id.identity is not None
    assert profiles.c.business_id.identity.start == 60000
    assert profiles.c.business_id.identity.always is True
    assert profiles.c.business_id.nullable is False
    assert "profiles_business_id_key" in {
        constraint.name for constraint in profiles.constraints
    }


def test_profile_single_value_preferences_reference_lookup_tables() -> None:
    expected_targets = {
        "meal_price_preference_id": "meal_price_preferences.id",
        "dietary_preference_id": "dietary_preferences.id",
        "social_preference_id": "social_preferences.id",
    }

    for column_name, target in expected_targets.items():
        foreign_key = _foreign_key("profiles", column_name)
        assert foreign_key.target_fullname == target
        assert foreign_key.ondelete == "RESTRICT"
        assert _is_indexed("profiles", column_name)


def test_profile_lists_use_join_tables_without_id_arrays() -> None:
    expected_join_tables = {
        "user_interests": ("interest_id", "interests.id"),
        "user_food_restrictions": (
            "food_restriction_id",
            "food_restrictions.id",
        ),
        "user_languages": ("language_id", "languages.id"),
    }

    for table_name, (lookup_column, lookup_target) in expected_join_tables.items():
        table = Base.metadata.tables[table_name]
        assert [column.name for column in table.primary_key.columns] == [
            "user_id",
            lookup_column,
        ]
        assert _foreign_key(table_name, "user_id").target_fullname == "users.id"
        assert _foreign_key(table_name, "user_id").ondelete == "CASCADE"
        assert _foreign_key(table_name, lookup_column).target_fullname == lookup_target
        assert _foreign_key(table_name, lookup_column).ondelete == "RESTRICT"
        assert _is_indexed(table_name, lookup_column)

    profiles = Base.metadata.tables["profiles"]
    assert "interest_ids" not in profiles.c
    assert "food_restriction_ids" not in profiles.c
