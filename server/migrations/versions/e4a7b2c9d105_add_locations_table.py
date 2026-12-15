"""Add locations table.

Revision ID: e4a7b2c9d105
Revises: c2f8d9a1b4e6
Create Date: 2026-10-26
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "e4a7b2c9d105"
down_revision: str | None = "c2f8d9a1b4e6"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "locations",
        sa.Column(
            "id",
            sa.BigInteger(),
            sa.Identity(always=True),
            primary_key=True,
        ),
        sa.Column("city_code", sa.Text(), nullable=False),
        sa.Column("city_name", sa.Text(), nullable=False),
        sa.Column("area_name", sa.Text()),
        sa.Column("address", sa.Text()),
        sa.Column("latitude", sa.Numeric(9, 6)),
        sa.Column("longitude", sa.Numeric(9, 6)),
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
        sa.CheckConstraint(
            "char_length(btrim(city_code)) between 1 and 50",
            name="locations_city_code_length_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(city_name)) between 1 and 100",
            name="locations_city_name_length_check",
        ),
        sa.CheckConstraint(
            "area_name is null or char_length(btrim(area_name)) between 1 and 100",
            name="locations_area_name_length_check",
        ),
        sa.CheckConstraint(
            "address is null or char_length(btrim(address)) between 1 and 300",
            name="locations_address_length_check",
        ),
        sa.CheckConstraint(
            "(latitude is null and longitude is null) or "
            "(latitude between -90 and 90 and longitude between -180 and 180)",
            name="locations_coordinates_check",
        ),
    )
    op.create_index("locations_city_code_idx", "locations", ["city_code"])
    op.execute(
        "create trigger locations_set_updated_at "
        "before update on locations "
        "for each row execute function set_updated_at()"
    )

    op.add_column("venues", sa.Column("location_id", sa.BigInteger()))
    op.execute(
        "insert into locations "
        "(id, city_code, city_name, area_name, address) "
        "overriding system value "
        "select id, city_code, city_code, area_name, address from venues"
    )
    op.execute("update venues set location_id = id")
    op.execute(
        "select setval(" 
        "pg_get_serial_sequence('locations', 'id'), "
        "coalesce((select max(id) from locations), 1), "
        "exists(select 1 from locations))"
    )
    op.alter_column("venues", "location_id", nullable=False)
    op.create_foreign_key(
        "venues_location_id_fkey",
        "venues",
        "locations",
        ["location_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_index("venues_location_id_idx", "venues", ["location_id"])

    op.drop_index("venues_city_code_idx", table_name="venues")
    op.drop_constraint("venues_city_code_length_check", "venues", type_="check")
    op.drop_constraint("venues_area_name_length_check", "venues", type_="check")
    op.drop_constraint("venues_address_length_check", "venues", type_="check")
    op.drop_column("venues", "address")
    op.drop_column("venues", "area_name")
    op.drop_column("venues", "city_code")


def downgrade() -> None:
    op.add_column("venues", sa.Column("city_code", sa.Text()))
    op.add_column("venues", sa.Column("area_name", sa.Text()))
    op.add_column("venues", sa.Column("address", sa.Text()))
    op.execute(
        "update venues set "
        "city_code = locations.city_code, "
        "area_name = locations.area_name, "
        "address = locations.address "
        "from locations where locations.id = venues.location_id"
    )
    op.alter_column("venues", "city_code", nullable=False)
    op.create_check_constraint(
        "venues_city_code_length_check",
        "venues",
        "char_length(btrim(city_code)) between 1 and 50",
    )
    op.create_check_constraint(
        "venues_area_name_length_check",
        "venues",
        "area_name is null or char_length(btrim(area_name)) between 1 and 100",
    )
    op.create_check_constraint(
        "venues_address_length_check",
        "venues",
        "address is null or char_length(btrim(address)) between 1 and 300",
    )
    op.create_index("venues_city_code_idx", "venues", ["city_code"])

    op.drop_index("venues_location_id_idx", table_name="venues")
    op.drop_constraint("venues_location_id_fkey", "venues", type_="foreignkey")
    op.drop_column("venues", "location_id")
    op.drop_index("locations_city_code_idx", table_name="locations")
    op.drop_table("locations")
