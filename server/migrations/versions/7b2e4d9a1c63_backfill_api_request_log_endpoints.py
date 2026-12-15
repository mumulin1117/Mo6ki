"""Backfill complete route templates for API request logs.

Revision ID: 7b2e4d9a1c63
Revises: 4d8c2b1e7f90
"""

from collections.abc import Sequence

from alembic import op


revision: str = "7b2e4d9a1c63"
down_revision: str | None = "4d8c2b1e7f90"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute(
        """
        with unique_matches as (
            select
                logs.id as log_id,
                min(catalog.id) as endpoint_id,
                min(catalog.route_template) as route_template
            from api_request_logs as logs
            join api_endpoint_catalog as catalog
              on catalog.method = logs.method
             and (
                 catalog.route_template = logs.route_template
                 or right(catalog.route_template, char_length(logs.route_template))
                    = logs.route_template
             )
            where logs.endpoint_id is null
            group by logs.id
            having count(*) = 1
        )
        update api_request_logs as logs
        set
            endpoint_id = unique_matches.endpoint_id,
            route_template = unique_matches.route_template
        from unique_matches
        where logs.id = unique_matches.log_id
        """
    )


def downgrade() -> None:
    pass
