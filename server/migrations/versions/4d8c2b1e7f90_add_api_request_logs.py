"""Add API endpoint catalog and request logs.

Revision ID: 4d8c2b1e7f90
Revises: 1f4c8a2b7d90
"""

from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = "4d8c2b1e7f90"
down_revision: str | None = "1f4c8a2b7d90"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "api_endpoint_catalog",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            nullable=False,
        ),
        sa.Column("endpoint_code", sa.Text(), nullable=False),
        sa.Column("method", sa.Text(), nullable=False),
        sa.Column("route_template", sa.Text(), nullable=False),
        sa.Column("name_zh", sa.Text(), nullable=False),
        sa.Column("module", sa.Text(), nullable=False),
        sa.Column("description_zh", sa.Text(), nullable=True),
        sa.Column(
            "is_active",
            sa.Boolean(),
            nullable=False,
            server_default=sa.text("true"),
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "method in ('DELETE', 'GET', 'PATCH', 'POST', 'PUT')",
            name="api_endpoint_catalog_method_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(endpoint_code)) between 1 and 200",
            name="api_endpoint_catalog_code_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(route_template)) between 1 and 500",
            name="api_endpoint_catalog_route_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(name_zh)) between 1 and 100",
            name="api_endpoint_catalog_name_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(module)) between 1 and 50",
            name="api_endpoint_catalog_module_length_check",
        ),
        sa.PrimaryKeyConstraint("id", name="api_endpoint_catalog_pkey"),
        sa.UniqueConstraint(
            "endpoint_code",
            name="api_endpoint_catalog_code_key",
        ),
        sa.UniqueConstraint(
            "method",
            "route_template",
            name="api_endpoint_catalog_method_route_key",
        ),
    )
    op.create_table(
        "api_request_logs",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            nullable=False,
        ),
        sa.Column("request_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("trace_id", sa.Text(), nullable=True),
        sa.Column("endpoint_id", sa.BigInteger(), nullable=True),
        sa.Column("user_id", sa.BigInteger(), nullable=True),
        sa.Column("method", sa.Text(), nullable=False),
        sa.Column("route_template", sa.Text(), nullable=False),
        sa.Column("request_path", sa.Text(), nullable=False),
        sa.Column(
            "query_params",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default=sa.text("'{}'::jsonb"),
        ),
        sa.Column("response_status", sa.Integer(), nullable=False),
        sa.Column("duration_ms", sa.Integer(), nullable=False),
        sa.Column("client_ip", sa.Text(), nullable=True),
        sa.Column("user_agent", sa.Text(), nullable=True),
        sa.Column("error_type", sa.Text(), nullable=True),
        sa.Column("error_message", sa.Text(), nullable=True),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "duration_ms >= 0",
            name="api_request_logs_duration_check",
        ),
        sa.CheckConstraint(
            "method in ('DELETE', 'GET', 'PATCH', 'POST', 'PUT')",
            name="api_request_logs_method_check",
        ),
        sa.CheckConstraint(
            "response_status between 100 and 599",
            name="api_request_logs_response_status_check",
        ),
        sa.ForeignKeyConstraint(
            ["endpoint_id"],
            ["api_endpoint_catalog.id"],
            name="api_request_logs_endpoint_id_fkey",
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="api_request_logs_user_id_fkey",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="api_request_logs_pkey"),
        sa.UniqueConstraint(
            "request_id",
            name="api_request_logs_request_id_key",
        ),
    )
    op.create_index(
        "api_request_logs_started_id_idx",
        "api_request_logs",
        ["started_at", "id"],
    )
    op.create_index(
        "api_request_logs_endpoint_started_idx",
        "api_request_logs",
        ["endpoint_id", "started_at"],
    )
    op.create_index(
        "api_request_logs_user_started_idx",
        "api_request_logs",
        ["user_id", "started_at"],
    )
    op.create_index(
        "api_request_logs_status_started_idx",
        "api_request_logs",
        ["response_status", "started_at"],
    )
    op.create_index(
        "api_request_logs_trace_id_idx",
        "api_request_logs",
        ["trace_id"],
        postgresql_where=sa.text("trace_id is not null"),
    )


def downgrade() -> None:
    op.drop_index("api_request_logs_trace_id_idx", table_name="api_request_logs")
    op.drop_index("api_request_logs_status_started_idx", table_name="api_request_logs")
    op.drop_index("api_request_logs_user_started_idx", table_name="api_request_logs")
    op.drop_index("api_request_logs_endpoint_started_idx", table_name="api_request_logs")
    op.drop_index("api_request_logs_started_id_idx", table_name="api_request_logs")
    op.drop_table("api_request_logs")
    op.drop_table("api_endpoint_catalog")
