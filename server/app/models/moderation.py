from datetime import datetime

from sqlalchemy import BigInteger, CheckConstraint, DateTime, ForeignKey, Identity, Index, String, Text, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class AccountAppeal(Base):
    __tablename__ = "account_appeals"
    __table_args__ = (
        CheckConstraint(
            "status in ('submitted', 'under_review', 'upheld', 'denied')",
            name="account_appeals_status_check",
        ),
        CheckConstraint(
            "char_length(btrim(reason)) between 10 and 4000",
            name="account_appeals_reason_length_check",
        ),
        CheckConstraint(
            "review_note is null or char_length(review_note) <= 4000",
            name="account_appeals_review_note_length_check",
        ),
        Index("account_appeals_user_id_created_at_idx", "user_id", "created_at"),
        Index("account_appeals_status_created_at_idx", "status", "created_at"),
        Index(
            "account_appeals_user_open_key",
            "user_id",
            unique=True,
            postgresql_where=text("status in ('submitted', 'under_review')"),
        ),
    )

    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    user_id: Mapped[int] = mapped_column(
        BigInteger, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False
    )
    reason: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'submitted'")
    )
    review_note: Mapped[str | None] = mapped_column(Text)
    reviewed_by: Mapped[str | None] = mapped_column(Text)
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class SafetyEvent(Base):
    __tablename__ = "safety_events"
    __table_args__ = (
        CheckConstraint(
            "category in ('threat', 'harassment', 'offline_incident', 'self_harm', 'other')",
            name="safety_events_category_check",
        ),
        CheckConstraint(
            "severity in ('low', 'medium', 'high', 'critical')",
            name="safety_events_severity_check",
        ),
        CheckConstraint(
            "status in ('submitted', 'triaged', 'escalated', 'resolved', 'closed')",
            name="safety_events_status_check",
        ),
        CheckConstraint(
            "char_length(btrim(details)) between 10 and 8000",
            name="safety_events_details_length_check",
        ),
        CheckConstraint(
            "resolution_note is null or char_length(resolution_note) <= 4000",
            name="safety_events_resolution_note_length_check",
        ),
        Index("safety_events_reporter_user_id_created_at_idx", "reporter_user_id", "created_at"),
        Index("safety_events_status_severity_created_at_idx", "status", "severity", "created_at"),
    )

    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    reporter_user_id: Mapped[int] = mapped_column(
        BigInteger, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False
    )
    category: Mapped[str] = mapped_column(Text, nullable=False)
    details: Mapped[str] = mapped_column(Text, nullable=False)
    severity: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'medium'")
    )
    status: Mapped[str] = mapped_column(
        Text, nullable=False, server_default=text("'submitted'")
    )
    assigned_to: Mapped[str | None] = mapped_column(Text)
    resolution_note: Mapped[str | None] = mapped_column(Text)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class ModerationAction(Base):
    __tablename__ = "moderation_actions"
    __table_args__ = (
        CheckConstraint(
            "action in ('restrict', 'suspend', 'reinstate')",
            name="moderation_actions_action_check",
        ),
        CheckConstraint(
            "char_length(btrim(reason)) between 3 and 4000",
            name="moderation_actions_reason_length_check",
        ),
        Index("moderation_actions_subject_user_id_created_at_idx", "subject_user_id", "created_at"),
    )

    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    subject_user_id: Mapped[int] = mapped_column(
        BigInteger, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False
    )
    action: Mapped[str] = mapped_column(Text, nullable=False)
    reason: Mapped[str] = mapped_column(Text, nullable=False)
    actor: Mapped[str] = mapped_column(Text, nullable=False)
    source_type: Mapped[str | None] = mapped_column(Text)
    source_reference: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class SupportRequest(Base):
    __tablename__ = "support_requests"
    __table_args__ = (Index("support_user_created_idx", "user_id", "created_at"),)

    id: Mapped[int] = mapped_column(BigInteger, Identity(), primary_key=True)
    user_id: Mapped[int] = mapped_column(BigInteger, ForeignKey("users.id", ondelete="CASCADE"))
    message: Mapped[str] = mapped_column(String(2000))
    reply: Mapped[str | None] = mapped_column(String(4000))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    replied_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
