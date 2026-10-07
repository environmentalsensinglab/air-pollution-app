"""polling boxes, poll runs, settings, heartbeats, sensor display fields

Revision ID: e5f6a7b8c9d0
Revises: d4e5f6a7b8c9
Create Date: 2026-10-08 10:00:00.000000

Replaces the single bounding box from the environment with named boxes stored
in the database (seeded with "Modiin" from the existing PURPLEAIR_BBOX_*
values, so behaviour is unchanged).
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'e5f6a7b8c9d0'
down_revision: Union[str, Sequence[str], None] = 'd4e5f6a7b8c9'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "polling_boxes",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("name", sa.String(100), nullable=False),
        sa.Column("north", sa.Float, nullable=False),
        sa.Column("south", sa.Float, nullable=False),
        sa.Column("east", sa.Float, nullable=False),
        sa.Column("west", sa.Float, nullable=False),
        sa.Column("is_active", sa.Boolean, nullable=False, server_default=sa.true()),
        sa.Column("sort_order", sa.Integer, nullable=False, server_default="0"),
        sa.Column("next_poll_at", sa.DateTime(timezone=True)),
        sa.Column("last_poll_at", sa.DateTime(timezone=True)),
        sa.Column("last_success_at", sa.DateTime(timezone=True)),
        sa.Column("last_status", sa.String(20)),
        sa.Column("last_error", sa.Text),
        sa.Column("consecutive_failures", sa.Integer, nullable=False, server_default="0"),
        sa.Column("last_sensor_count", sa.Integer),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("north > south", name="ck_polling_boxes_ns"),
        sa.CheckConstraint("east > west", name="ck_polling_boxes_ew"),
        sa.CheckConstraint("north <= 90 AND south >= -90", name="ck_polling_boxes_lat"),
        sa.CheckConstraint("east <= 180 AND west >= -180", name="ck_polling_boxes_lon"),
    )
    op.execute("CREATE UNIQUE INDEX uq_polling_boxes_name_lower ON polling_boxes (lower(name))")

    op.create_table(
        "poll_runs",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("box_id", postgresql.UUID(as_uuid=True),
                  sa.ForeignKey("polling_boxes.id", ondelete="CASCADE"), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("duration_ms", sa.Integer),
        sa.Column("status", sa.String(20), nullable=False),
        sa.Column("sensors_fetched", sa.Integer, nullable=False, server_default="0"),
        sa.Column("readings_inserted", sa.Integer, nullable=False, server_default="0"),
        sa.Column("duplicates", sa.Integer, nullable=False, server_default="0"),
        sa.Column("failed", sa.Integer, nullable=False, server_default="0"),
        sa.Column("error", sa.Text),
    )
    op.create_index("ix_poll_runs_box_id", "poll_runs", ["box_id"])
    op.create_index("ix_poll_runs_started_at", "poll_runs", ["started_at"])

    op.create_table(
        "app_settings",
        sa.Column("key", sa.String(100), primary_key=True),
        sa.Column("value", sa.Text, nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_table(
        "system_heartbeats",
        sa.Column("name", sa.String(50), primary_key=True),
        sa.Column("last_beat", sa.DateTime(timezone=True), nullable=False),
    )

    op.add_column("sensors", sa.Column("display_name", sa.String))
    op.add_column("sensors", sa.Column("is_hidden", sa.Boolean, nullable=False, server_default=sa.false()))
    op.add_column("sensors", sa.Column("last_seen_at", sa.DateTime(timezone=True)))
    # Existing sensors: their newest stored reading is when we last saw them.
    op.execute("""
        UPDATE sensors s SET last_seen_at = r.latest
        FROM (SELECT sensor_id, max(timestamp) AS latest FROM readings GROUP BY sensor_id) r
        WHERE r.sensor_id = s.id
    """)

    # Seed the existing area as the first box, and the poll interval setting.
    from app.core.purpleair_config import (
        POLLING_INTERVAL_SECONDS,
        PURPLEAIR_BBOX_NWLAT,
        PURPLEAIR_BBOX_NWLNG,
        PURPLEAIR_BBOX_SELAT,
        PURPLEAIR_BBOX_SELNG,
    )
    boxes = sa.table(
        "polling_boxes",
        sa.column("id", postgresql.UUID(as_uuid=True)), sa.column("name", sa.String),
        sa.column("north", sa.Float), sa.column("south", sa.Float),
        sa.column("east", sa.Float), sa.column("west", sa.Float),
        sa.column("sort_order", sa.Integer),
    )
    import uuid
    op.bulk_insert(boxes, [{
        "id": uuid.uuid4(), "name": "Modiin",
        "north": PURPLEAIR_BBOX_NWLAT, "south": PURPLEAIR_BBOX_SELAT,
        "east": PURPLEAIR_BBOX_SELNG, "west": PURPLEAIR_BBOX_NWLNG,
        "sort_order": 0,
    }])
    settings = sa.table("app_settings", sa.column("key", sa.String), sa.column("value", sa.Text))
    op.bulk_insert(settings, [{"key": "polling_interval_seconds", "value": str(int(POLLING_INTERVAL_SECONDS))}])


def downgrade() -> None:
    op.drop_column("sensors", "last_seen_at")
    op.drop_column("sensors", "is_hidden")
    op.drop_column("sensors", "display_name")
    op.drop_table("system_heartbeats")
    op.drop_table("app_settings")
    op.drop_table("poll_runs")
    op.execute("DROP INDEX IF EXISTS uq_polling_boxes_name_lower")
    op.drop_table("polling_boxes")
