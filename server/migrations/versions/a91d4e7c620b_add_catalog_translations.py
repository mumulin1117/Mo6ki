"""Add localized catalog labels.

Revision ID: a91d4e7c620b
Revises: f6b8c3d4e217
Create Date: 2026-10-26
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "a91d4e7c620b"
down_revision: str | None = "f6b8c3d4e217"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


CATALOG_TRANSLATIONS = {
    "interest_translations": (
        "interests",
        "interest_id",
        (
            ("food", "es", "Comida"),
            ("food", "zh-Hans", "美食"),
            ("spicy_food", "es", "Comida picante"),
            ("spicy_food", "zh-Hans", "辣味美食"),
            ("coffee", "es", "Café"),
            ("coffee", "zh-Hans", "咖啡"),
            ("travel", "es", "Viajes"),
            ("travel", "zh-Hans", "旅行"),
            ("photography", "es", "Fotografía"),
            ("photography", "zh-Hans", "摄影"),
            ("city_walks", "es", "Paseos urbanos"),
            ("city_walks", "zh-Hans", "城市漫步"),
            ("art", "es", "Arte"),
            ("art", "zh-Hans", "艺术"),
            ("music", "es", "Música"),
            ("music", "zh-Hans", "音乐"),
            ("film", "es", "Cine"),
            ("film", "zh-Hans", "电影"),
            ("books", "es", "Libros"),
            ("books", "zh-Hans", "阅读"),
            ("technology", "es", "Tecnología"),
            ("technology", "zh-Hans", "科技"),
            ("fitness", "es", "Ejercicio"),
            ("fitness", "zh-Hans", "健身"),
            ("outdoors", "es", "Aire libre"),
            ("outdoors", "zh-Hans", "户外活动"),
            ("ramen", "es", "Ramen"),
            ("ramen", "zh-Hans", "拉面"),
            ("design", "es", "Diseño"),
            ("design", "zh-Hans", "设计"),
            ("running", "es", "Correr"),
            ("running", "zh-Hans", "跑步"),
            ("italian", "es", "Cocina italiana"),
            ("italian", "zh-Hans", "意大利美食"),
        ),
    ),
    "meal_price_preference_translations": (
        "meal_price_preferences",
        "meal_price_preference_id",
        (),
    ),
    "dietary_preference_translations": (
        "dietary_preferences",
        "dietary_preference_id",
        (
            ("no_preference", "es", "Sin preferencia"),
            ("no_preference", "zh-Hans", "无偏好"),
            ("vegetarian", "es", "Vegetariana"),
            ("vegetarian", "zh-Hans", "素食"),
            ("vegan", "es", "Vegana"),
            ("vegan", "zh-Hans", "纯素"),
            ("pescatarian", "es", "Pescetariana"),
            ("pescatarian", "zh-Hans", "鱼素"),
        ),
    ),
    "food_restriction_translations": (
        "food_restrictions",
        "food_restriction_id",
        (
            ("gluten_free", "es", "Sin gluten"),
            ("gluten_free", "zh-Hans", "无麸质"),
            ("dairy_free", "es", "Sin lácteos"),
            ("dairy_free", "zh-Hans", "无乳制品"),
            ("no_pork", "es", "Sin cerdo"),
            ("no_pork", "zh-Hans", "不吃猪肉"),
            ("no_beef", "es", "Sin res"),
            ("no_beef", "zh-Hans", "不吃牛肉"),
            ("no_seafood", "es", "Sin mariscos"),
            ("no_seafood", "zh-Hans", "不吃海鲜"),
        ),
    ),
    "language_translations": (
        "languages",
        "language_id",
        (
            ("english", "es", "Inglés"),
            ("english", "zh-Hans", "英语"),
            ("spanish", "es", "Español"),
            ("spanish", "zh-Hans", "西班牙语"),
            ("french", "es", "Francés"),
            ("french", "zh-Hans", "法语"),
            ("mandarin", "es", "Chino mandarín"),
            ("mandarin", "zh-Hans", "普通话"),
            ("german", "es", "Alemán"),
            ("german", "zh-Hans", "德语"),
            ("italian", "es", "Italiano"),
            ("italian", "zh-Hans", "意大利语"),
            ("portuguese", "es", "Portugués"),
            ("portuguese", "zh-Hans", "葡萄牙语"),
            ("japanese", "es", "Japonés"),
            ("japanese", "zh-Hans", "日语"),
            ("korean", "es", "Coreano"),
            ("korean", "zh-Hans", "韩语"),
            ("arabic", "es", "Árabe"),
            ("arabic", "zh-Hans", "阿拉伯语"),
        ),
    ),
    "social_preference_translations": (
        "social_preferences",
        "social_preference_id",
        (
            ("conversation_starter", "es", "Inicio la conversación"),
            ("conversation_starter", "zh-Hans", "我会主动开启话题"),
            ("warm_up_slowly", "es", "Necesito tiempo para entrar en confianza"),
            ("warm_up_slowly", "zh-Hans", "我会慢慢熟悉起来"),
            ("balanced", "es", "Un poco de ambos"),
            ("balanced", "zh-Hans", "两者都有一点"),
        ),
    ),
}


LOCATION_TRANSLATIONS = (
    ("ES", "MAD", "en", "Madrid"),
    ("ES", "MAD", "zh-Hans", "马德里"),
    ("ES", "BCN", "en", "Barcelona"),
    ("ES", "BCN", "zh-Hans", "巴塞罗那"),
    ("ES", "VLC", "en", "Valencia"),
    ("ES", "VLC", "zh-Hans", "瓦伦西亚"),
    ("ES", "SVQ", "en", "Seville"),
    ("ES", "SVQ", "zh-Hans", "塞维利亚"),
    ("ES", "AGP", "en", "Málaga"),
    ("ES", "AGP", "zh-Hans", "马拉加"),
    ("ES", "BIO", "en", "Bilbao"),
    ("ES", "BIO", "zh-Hans", "毕尔巴鄂"),
    ("ES", "ZAZ", "en", "Zaragoza"),
    ("ES", "ZAZ", "zh-Hans", "萨拉戈萨"),
    ("ES", "GRX", "en", "Granada"),
    ("ES", "GRX", "zh-Hans", "格拉纳达"),
    ("MX", "MEX", "en", "Mexico City"),
    ("MX", "MEX", "zh-Hans", "墨西哥城"),
    ("MX", "GDL", "en", "Guadalajara"),
    ("MX", "GDL", "zh-Hans", "瓜达拉哈拉"),
    ("MX", "MTY", "en", "Monterrey"),
    ("MX", "MTY", "zh-Hans", "蒙特雷"),
    ("MX", "PBC", "en", "Puebla"),
    ("MX", "PBC", "zh-Hans", "普埃布拉"),
    ("MX", "TIJ", "en", "Tijuana"),
    ("MX", "TIJ", "zh-Hans", "蒂华纳"),
    ("MX", "CUN", "en", "Cancún"),
    ("MX", "CUN", "zh-Hans", "坎昆"),
    ("MX", "MID", "en", "Mérida"),
    ("MX", "MID", "zh-Hans", "梅里达"),
    ("MX", "OAX", "en", "Oaxaca"),
    ("MX", "OAX", "zh-Hans", "瓦哈卡"),
)


def _create_catalog_translation_table(
    table_name: str,
    parent_table_name: str,
    parent_id_column: str,
) -> None:
    op.create_table(
        table_name,
        sa.Column(parent_id_column, sa.BigInteger(), nullable=False),
        sa.Column("locale", sa.Text(), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("description", sa.Text()),
        sa.ForeignKeyConstraint(
            [parent_id_column],
            [f"{parent_table_name}.id"],
            name=f"{table_name}_parent_fkey",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint(
            parent_id_column,
            "locale",
            name=f"{table_name}_pkey",
        ),
        sa.CheckConstraint(
            "locale ~ '^[a-z]{2}(-[A-Za-z0-9]{2,8})*$'",
            name=f"{table_name}_locale_format_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(name)) between 1 and 100",
            name=f"{table_name}_name_length_check",
        ),
        sa.CheckConstraint(
            "description is null or char_length(description) <= 500",
            name=f"{table_name}_description_length_check",
        ),
    )
    op.create_index(f"{table_name}_locale_idx", table_name, ["locale"])


def _sql_literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def _insert_catalog_translations(
    table_name: str,
    parent_table_name: str,
    parent_id_column: str,
    rows: tuple[tuple[str, str, str], ...],
) -> None:
    if not rows:
        return
    values = ", ".join(
        f"({_sql_literal(code)}, {_sql_literal(locale)}, {_sql_literal(name)})"
        for code, locale, name in rows
    )
    op.execute(
        f"insert into {table_name} ({parent_id_column}, locale, name) "
        f"select parent.id, translated.locale, translated.name "
        f"from (values {values}) as translated(code, locale, name) "
        f"join {parent_table_name} as parent on parent.code = translated.code "
        f"on conflict ({parent_id_column}, locale) do update "
        "set name = excluded.name"
    )


def upgrade() -> None:
    for table_name, (parent_table, parent_id_column, _) in CATALOG_TRANSLATIONS.items():
        _create_catalog_translation_table(
            table_name,
            parent_table,
            parent_id_column,
        )

    op.create_table(
        "location_translations",
        sa.Column("location_id", sa.BigInteger(), nullable=False),
        sa.Column("locale", sa.Text(), nullable=False),
        sa.Column("city_name", sa.Text(), nullable=False),
        sa.Column("area_name", sa.Text()),
        sa.ForeignKeyConstraint(
            ["location_id"],
            ["locations.id"],
            name="location_translations_location_id_fkey",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint(
            "location_id",
            "locale",
            name="location_translations_pkey",
        ),
        sa.CheckConstraint(
            "locale ~ '^[a-z]{2}(-[A-Za-z0-9]{2,8})*$'",
            name="location_translations_locale_format_check",
        ),
        sa.CheckConstraint(
            "char_length(btrim(city_name)) between 1 and 100",
            name="location_translations_city_name_length_check",
        ),
        sa.CheckConstraint(
            "area_name is null or char_length(btrim(area_name)) between 1 and 100",
            name="location_translations_area_name_length_check",
        ),
    )
    op.create_index(
        "location_translations_locale_idx",
        "location_translations",
        ["locale"],
    )

    for table_name, (parent_table, parent_id_column, rows) in CATALOG_TRANSLATIONS.items():
        _insert_catalog_translations(
            table_name,
            parent_table,
            parent_id_column,
            rows,
        )

    location_values = ", ".join(
        "(" + ", ".join(_sql_literal(value) for value in row) + ")"
        for row in LOCATION_TRANSLATIONS
    )
    op.execute(
        "insert into location_translations (location_id, locale, city_name) "
        "select location.id, translated.locale, translated.city_name "
        f"from (values {location_values}) "
        "as translated(country_code, city_code, locale, city_name) "
        "join locations as location "
        "on location.country_code = translated.country_code "
        "and location.city_code = translated.city_code "
        "on conflict (location_id, locale) do update "
        "set city_name = excluded.city_name"
    )


def downgrade() -> None:
    op.drop_index(
        "location_translations_locale_idx",
        table_name="location_translations",
    )
    op.drop_table("location_translations")
    for table_name in reversed(tuple(CATALOG_TRANSLATIONS)):
        op.drop_index(f"{table_name}_locale_idx", table_name=table_name)
        op.drop_table(table_name)
