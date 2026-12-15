"""Add moderation workflow and Apple revocation credential.

Revision ID: 7e2a9c4d6f10
Revises: 2d4f8a6c1b90
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "7e2a9c4d6f10"
down_revision: str | None = "2d4f8a6c1b90"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("auth_identities", sa.Column("apple_refresh_token", sa.Text()))

    op.add_column(
        "user_reports",
        sa.Column("category", sa.Text(), server_default="other", nullable=False),
    )
    op.add_column("user_reports", sa.Column("details", sa.Text()))
    op.add_column(
        "user_reports",
        sa.Column("status", sa.Text(), server_default="submitted", nullable=False),
    )
    op.add_column("user_reports", sa.Column("reviewed_at", sa.DateTime(timezone=True)))
    op.add_column("user_reports", sa.Column("resolution_note", sa.Text()))
    op.add_column(
        "user_reports",
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
    )
    op.create_check_constraint(
        "user_reports_category_check",
        "user_reports",
        "category in ('inappropriate', 'harassment', 'scam', 'other')",
    )
    op.create_check_constraint(
        "user_reports_status_check",
        "user_reports",
        "status in ('submitted', 'under_review', 'resolved', 'dismissed')",
    )
    op.create_check_constraint(
        "user_reports_details_length_check",
        "user_reports",
        "details is null or char_length(details) <= 2000",
    )
    op.create_check_constraint(
        "user_reports_resolution_note_length_check",
        "user_reports",
        "resolution_note is null or char_length(resolution_note) <= 2000",
    )
    op.create_index(
        "user_reports_status_created_at_idx",
        "user_reports",
        ["status", "created_at"],
    )

    op.create_table(
        "account_appeals",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=True), nullable=False),
        sa.Column("user_id", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("status", sa.Text(), server_default="submitted", nullable=False),
        sa.Column("review_note", sa.Text()),
        sa.Column("reviewed_by", sa.Text()),
        sa.Column("reviewed_at", sa.DateTime(timezone=True)),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("status in ('submitted', 'under_review', 'upheld', 'denied')", name="account_appeals_status_check"),
        sa.CheckConstraint("char_length(btrim(reason)) between 10 and 4000", name="account_appeals_reason_length_check"),
        sa.CheckConstraint("review_note is null or char_length(review_note) <= 4000", name="account_appeals_review_note_length_check"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id", name="account_appeals_pkey"),
    )
    op.create_index("account_appeals_user_id_created_at_idx", "account_appeals", ["user_id", "created_at"])
    op.create_index("account_appeals_status_created_at_idx", "account_appeals", ["status", "created_at"])
    op.create_index(
        "account_appeals_user_open_key",
        "account_appeals",
        ["user_id"],
        unique=True,
        postgresql_where=sa.text("status in ('submitted', 'under_review')"),
    )

    op.create_table(
        "safety_events",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=True), nullable=False),
        sa.Column("reporter_user_id", sa.BigInteger(), nullable=False),
        sa.Column("category", sa.Text(), nullable=False),
        sa.Column("details", sa.Text(), nullable=False),
        sa.Column("severity", sa.Text(), server_default="medium", nullable=False),
        sa.Column("status", sa.Text(), server_default="submitted", nullable=False),
        sa.Column("assigned_to", sa.Text()),
        sa.Column("resolution_note", sa.Text()),
        sa.Column("resolved_at", sa.DateTime(timezone=True)),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("category in ('threat', 'harassment', 'offline_incident', 'self_harm', 'other')", name="safety_events_category_check"),
        sa.CheckConstraint("severity in ('low', 'medium', 'high', 'critical')", name="safety_events_severity_check"),
        sa.CheckConstraint("status in ('submitted', 'triaged', 'escalated', 'resolved', 'closed')", name="safety_events_status_check"),
        sa.CheckConstraint("char_length(btrim(details)) between 10 and 8000", name="safety_events_details_length_check"),
        sa.CheckConstraint("resolution_note is null or char_length(resolution_note) <= 4000", name="safety_events_resolution_note_length_check"),
        sa.ForeignKeyConstraint(["reporter_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id", name="safety_events_pkey"),
    )
    op.create_index("safety_events_reporter_user_id_created_at_idx", "safety_events", ["reporter_user_id", "created_at"])
    op.create_index("safety_events_status_severity_created_at_idx", "safety_events", ["status", "severity", "created_at"])

    op.create_table(
        "moderation_actions",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=True), nullable=False),
        sa.Column("subject_user_id", sa.BigInteger(), nullable=False),
        sa.Column("action", sa.Text(), nullable=False),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("actor", sa.Text(), nullable=False),
        sa.Column("source_type", sa.Text()),
        sa.Column("source_reference", sa.Text()),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("action in ('restrict', 'suspend', 'reinstate')", name="moderation_actions_action_check"),
        sa.CheckConstraint("char_length(btrim(reason)) between 3 and 4000", name="moderation_actions_reason_length_check"),
        sa.ForeignKeyConstraint(["subject_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id", name="moderation_actions_pkey"),
    )
    op.create_index("moderation_actions_subject_user_id_created_at_idx", "moderation_actions", ["subject_user_id", "created_at"])


def downgrade() -> None:
    op.drop_index("moderation_actions_subject_user_id_created_at_idx", table_name="moderation_actions")
    op.drop_table("moderation_actions")
    op.drop_index("safety_events_status_severity_created_at_idx", table_name="safety_events")
    op.drop_index("safety_events_reporter_user_id_created_at_idx", table_name="safety_events")
    op.drop_table("safety_events")
    op.drop_index("account_appeals_user_open_key", table_name="account_appeals")
    op.drop_index("account_appeals_status_created_at_idx", table_name="account_appeals")
    op.drop_index("account_appeals_user_id_created_at_idx", table_name="account_appeals")
    op.drop_table("account_appeals")
    op.drop_index("user_reports_status_created_at_idx", table_name="user_reports")
    op.drop_constraint("user_reports_resolution_note_length_check", "user_reports", type_="check")
    op.drop_constraint("user_reports_details_length_check", "user_reports", type_="check")
    op.drop_constraint("user_reports_status_check", "user_reports", type_="check")
    op.drop_constraint("user_reports_category_check", "user_reports", type_="check")
    op.drop_column("user_reports", "updated_at")
    op.drop_column("user_reports", "resolution_note")
    op.drop_column("user_reports", "reviewed_at")
    op.drop_column("user_reports", "status")
    op.drop_column("user_reports", "details")
    op.drop_column("user_reports", "category")
    op.drop_column("auth_identities", "apple_refresh_token")
