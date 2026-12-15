from datetime import datetime
from uuid import UUID

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ApiEndpointCatalog(Base):
    __tablename__ = "api_endpoint_catalog"
    __table_args__ = (
        UniqueConstraint(
            "method",
            "route_template",
            name="api_endpoint_catalog_method_route_key",
        ),
        UniqueConstraint("endpoint_code", name="api_endpoint_catalog_code_key"),
        CheckConstraint(
            "method in ('DELETE', 'GET', 'PATCH', 'POST', 'PUT')",
            name="api_endpoint_catalog_method_check",
        ),
        CheckConstraint(
            "char_length(btrim(endpoint_code)) between 1 and 200",
            name="api_endpoint_catalog_code_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(route_template)) between 1 and 500",
            name="api_endpoint_catalog_route_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(name_zh)) between 1 and 100",
            name="api_endpoint_catalog_name_length_check",
        ),
        CheckConstraint(
            "char_length(btrim(module)) between 1 and 50",
            name="api_endpoint_catalog_module_length_check",
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    endpoint_code: Mapped[str] = mapped_column(Text, nullable=False)
    method: Mapped[str] = mapped_column(Text, nullable=False)
    route_template: Mapped[str] = mapped_column(Text, nullable=False)
    name_zh: Mapped[str] = mapped_column(Text, nullable=False)
    module: Mapped[str] = mapped_column(Text, nullable=False)
    description_zh: Mapped[str | None] = mapped_column(Text)
    is_active: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        server_default=text("true"),
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )

class ApiRequestLog(Base):
    __tablename__ = "api_request_logs"
    __table_args__ = (
        CheckConstraint(
            "method in ('DELETE', 'GET', 'PATCH', 'POST', 'PUT')",
            name="api_request_logs_method_check",
        ),
        CheckConstraint(
            "response_status between 100 and 599",
            name="api_request_logs_response_status_check",
        ),
        CheckConstraint(
            "duration_ms >= 0",
            name="api_request_logs_duration_check",
        ),
        Index("api_request_logs_started_id_idx", "started_at", "id"),
        Index(
            "api_request_logs_endpoint_started_idx",
            "endpoint_id",
            "started_at",
        ),
        Index("api_request_logs_user_started_idx", "user_id", "started_at"),
        Index(
            "api_request_logs_status_started_idx",
            "response_status",
            "started_at",
        ),
        Index(
            "api_request_logs_trace_id_idx",
            "trace_id",
            postgresql_where=text("trace_id is not null"),
        ),
    )

    id: Mapped[int] = mapped_column(
        BigInteger,
        Identity(always=True),
        primary_key=True,
    )
    request_id: Mapped[UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        nullable=False,
        unique=True,
    )
    trace_id: Mapped[str | None] = mapped_column(Text)
    endpoint_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("api_endpoint_catalog.id", ondelete="SET NULL"),
    )
    user_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("users.id", ondelete="SET NULL"),
    )
    user_email_snapshot: Mapped[str | None] = mapped_column(
        Text,
        comment="Request-time email snapshot retained for API audit display.",
    )
    user_nickname_snapshot: Mapped[str | None] = mapped_column(
        Text,
        comment="Request-time profile name snapshot retained for API audit display.",
    )
    method: Mapped[str] = mapped_column(Text, nullable=False)
    route_template: Mapped[str] = mapped_column(Text, nullable=False)
    request_path: Mapped[str] = mapped_column(Text, nullable=False)
    query_params: Mapped[dict[str, object]] = mapped_column(
        JSONB,
        nullable=False,
        server_default=text("'{}'::jsonb"),
    )
    response_status: Mapped[int] = mapped_column(Integer, nullable=False)
    duration_ms: Mapped[int] = mapped_column(Integer, nullable=False)
    client_ip: Mapped[str | None] = mapped_column(Text)
    user_agent: Mapped[str | None] = mapped_column(Text)
    error_type: Mapped[str | None] = mapped_column(Text)
    error_message: Mapped[str | None] = mapped_column(Text)
    started_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
    )
    completed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
