"""Refine locations and seed popular cities.

Revision ID: f6b8c3d4e217
Revises: e4a7b2c9d105
Create Date: 2026-10-26
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "f6b8c3d4e217"
down_revision: str | None = "e4a7b2c9d105"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


POPULAR_CITIES = (
    ("ES", "MAD", "Madrid"),
    ("ES", "BCN", "Barcelona"),
    ("ES", "VLC", "Valencia"),
    ("ES", "SVQ", "Sevilla"),
    ("ES", "AGP", "Málaga"),
    ("ES", "BIO", "Bilbao"),
    ("ES", "ZAZ", "Zaragoza"),
    ("ES", "GRX", "Granada"),
    ("MX", "MEX", "Ciudad de México"),
    ("MX", "GDL", "Guadalajara"),
    ("MX", "MTY", "Monterrey"),
    ("MX", "PBC", "Puebla"),
    ("MX", "TIJ", "Tijuana"),
    ("MX", "CUN", "Cancún"),
    ("MX", "MID", "Mérida"),
    ("MX", "OAX", "Oaxaca"),
)


def upgrade() -> None:
    op.add_column("locations", sa.Column("country_code", sa.Text()))
    op.execute("update locations set country_code = 'ZZ'")
    op.alter_column("locations", "country_code", nullable=False)
    op.create_check_constraint(
        "locations_country_code_format_check",
        "locations",
        "country_code ~ '^[A-Z]{2}$'",
    )
    op.create_index(
        "locations_country_city_idx",
        "locations",
        ["country_code", "city_code"],
    )

    op.drop_constraint("locations_coordinates_check", "locations", type_="check")
    op.drop_column("locations", "longitude")
    op.drop_column("locations", "latitude")

    locations = sa.table(
        "locations",
        sa.column("country_code", sa.Text()),
        sa.column("city_code", sa.Text()),
        sa.column("city_name", sa.Text()),
    )
    op.bulk_insert(
        locations,
        [
            {
                "country_code": country_code,
                "city_code": city_code,
                "city_name": city_name,
            }
            for country_code, city_code, city_name in POPULAR_CITIES
        ],
    )


def downgrade() -> None:
    city_pairs = ", ".join(
        f"('{country_code}', '{city_code}')"
        for country_code, city_code, _ in POPULAR_CITIES
    )
    op.execute(
        "delete from locations "
        f"where (country_code, city_code) in ({city_pairs}) "
        "and not exists ("
        "select 1 from venues where venues.location_id = locations.id"
        ")"
    )

    op.add_column("locations", sa.Column("latitude", sa.Numeric(9, 6)))
    op.add_column("locations", sa.Column("longitude", sa.Numeric(9, 6)))
    op.create_check_constraint(
        "locations_coordinates_check",
        "locations",
        "(latitude is null and longitude is null) or "
        "(latitude between -90 and 90 and longitude between -180 and 180)",
    )

    op.drop_index("locations_country_city_idx", table_name="locations")
    op.drop_constraint(
        "locations_country_code_format_check",
        "locations",
        type_="check",
    )
    op.drop_column("locations", "country_code")
