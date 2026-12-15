from app import models  # noqa: F401
from app.db.base import Base


def test_email_codes_do_not_use_a_database_challenge_table() -> None:
    assert "email_auth_challenges" not in Base.metadata.tables


def test_auth_session_is_a_single_permanent_token_per_user() -> None:
    sessions = Base.metadata.tables["auth_sessions"]

    assert set(sessions.c.keys()) == {
        "id",
        "user_id",
        "token_hash",
        "created_at",
    }
    assert sessions.c.user_id.nullable is False
    assert sessions.c.token_hash.nullable is False

    unique_columns = {
        tuple(column.name for column in constraint.columns)
        for constraint in sessions.constraints
        if constraint.__class__.__name__ == "UniqueConstraint"
    }
    assert ("user_id",) in unique_columns
    assert ("token_hash",) in unique_columns

    user_foreign_key = next(iter(sessions.c.user_id.foreign_keys))
    assert user_foreign_key.target_fullname == "users.id"
    assert user_foreign_key.ondelete == "CASCADE"
