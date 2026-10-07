"""
Polling boxes and the bookkeeping around them.

A polling box is a named lat/lon rectangle. The poller asks PurpleAir for every
outdoor sensor inside each active box, on the box's own schedule. Sensors are
not tied to a box by a foreign key: membership is spatial (a sensor belongs to
every active box whose rectangle contains it), so overlapping boxes just work.
"""

import uuid

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Column,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    func,
)
from sqlalchemy.dialects.postgresql import UUID

from app.core.database import Base


class PollingBox(Base):
    __tablename__ = "polling_boxes"
    __table_args__ = (
        CheckConstraint("north > south", name="ck_polling_boxes_ns"),
        CheckConstraint("east > west", name="ck_polling_boxes_ew"),
        CheckConstraint("north <= 90 AND south >= -90", name="ck_polling_boxes_lat"),
        CheckConstraint("east <= 180 AND west >= -180", name="ck_polling_boxes_lon"),
        Index("uq_polling_boxes_name_lower", func.lower(Column("name")), unique=True),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    name = Column(String(100), nullable=False)
    north = Column(Float, nullable=False)
    south = Column(Float, nullable=False)
    east = Column(Float, nullable=False)
    west = Column(Float, nullable=False)
    is_active = Column(Boolean, nullable=False, default=True)
    sort_order = Column(Integer, nullable=False, default=0)

    # Poll state. next_poll_at NULL means "due now".
    next_poll_at = Column(DateTime(timezone=True), nullable=True)
    last_poll_at = Column(DateTime(timezone=True), nullable=True)
    last_success_at = Column(DateTime(timezone=True), nullable=True)
    last_status = Column(String(20), nullable=True)  # ok | empty | error
    last_error = Column(Text, nullable=True)
    consecutive_failures = Column(Integer, nullable=False, default=0)
    last_sensor_count = Column(Integer, nullable=True)

    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    updated_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now())


class PollRun(Base):
    """One poll of one box (kept 30 days)."""

    __tablename__ = "poll_runs"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    box_id = Column(UUID(as_uuid=True), ForeignKey("polling_boxes.id", ondelete="CASCADE"), nullable=False, index=True)
    started_at = Column(DateTime(timezone=True), nullable=False)
    duration_ms = Column(Integer, nullable=True)
    status = Column(String(20), nullable=False)  # ok | empty | error
    sensors_fetched = Column(Integer, nullable=False, default=0)
    readings_inserted = Column(Integer, nullable=False, default=0)
    duplicates = Column(Integer, nullable=False, default=0)
    failed = Column(Integer, nullable=False, default=0)
    error = Column(Text, nullable=True)


class AppSetting(Base):
    """Small key/value settings changeable at runtime (value stored as text)."""

    __tablename__ = "app_settings"

    key = Column(String(100), primary_key=True)
    value = Column(Text, nullable=False)
    updated_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now())


class SystemHeartbeat(Base):
    """Last time a background process proved it is alive (shown in admin status)."""

    __tablename__ = "system_heartbeats"

    name = Column(String(50), primary_key=True)
    last_beat = Column(DateTime(timezone=True), nullable=False)
