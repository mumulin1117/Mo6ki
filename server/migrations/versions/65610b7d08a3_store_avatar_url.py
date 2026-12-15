"""Store an absolute avatar URL instead of an object-storage key.

Revision ID: 65610b7d08a3
Revises: bc7d0be9002a
Create Date: 2026-10-23 14:37:27.888896
"""
from collections.abc import Sequence

from alembic import op


revision: str = "65610b7d08a3"
down_revision: str | None = "bc7d0be9002a"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.alter_column("profiles", "avatar_key", new_column_name="avatar_url")
    op.create_check_constraint(
        "profiles_avatar_url_format_check",
        "profiles",
        "avatar_url is null or "
        "(char_length(avatar_url) <= 2048 and "
        "avatar_url ~ '^https?://[^[:space:]]+$')",
    )


def downgrade() -> None:
    op.drop_constraint(
        "profiles_avatar_url_format_check",
        "profiles",
        type_="check",
    )
    op.alter_column("profiles", "avatar_url", new_column_name="avatar_key")
