"""readings_v2: unique (sensor, timestamp), estimated ambient columns, diagnostics

Revision ID: d4e5f6a7b8c9
Revises: c3d4e5f6a7b8
Create Date: 2026-10-07 12:00:00.000000

- De-duplicates rows and adds UNIQUE (sensor_id, timestamp) so a PurpleAir
  report can only be stored once (polls now stamp rows with last_seen).
- Drops indexes that duplicated each other or were never used.
- Adds channel_flags, rssi, uptime, ingest_version (NULL = legacy row).
- Adds temperature_est_c and humidity_est as STORED generated columns, which
  also fills in the whole history. Raw columns are untouched.
  temperature: 1.0227*raw_F - 9.3755 in Celsius = 1.0227*raw_C - 4.80506
  humidity:    1.4498*raw + 7.022, clamped to 0..100
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'd4e5f6a7b8c9'
down_revision: Union[str, Sequence[str], None] = 'c3d4e5f6a7b8'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

_DROP_INDEXES = [
    "ix_readings_aqi_value",
    "ix_readings_channel_a_status",
    "ix_readings_channel_b_status",
    "ix_readings_channel_disagreement",
    "ix_readings_sensor_id",
    "ix_readings_sensor_timestamp",
    "ix_readings_timestamp_hour",
    "ix_readings_health_status",
]


def upgrade() -> None:
    # Keep the first row of any duplicate (sensor_id, timestamp) pair.
    op.execute("""
        DELETE FROM readings r USING (
            SELECT id, ROW_NUMBER() OVER (
                PARTITION BY sensor_id, timestamp ORDER BY id
            ) AS rn FROM readings
        ) d WHERE r.id = d.id AND d.rn > 1
    """)

    for name in _DROP_INDEXES:
        op.execute(f"DROP INDEX IF EXISTS {name}")
    op.create_index(
        "uq_readings_sensor_timestamp", "readings", ["sensor_id", "timestamp"], unique=True
    )
    # ix_readings_timestamp already exists from the initial schema.

    op.add_column("readings", sa.Column("channel_flags", sa.Integer(), nullable=True))
    op.add_column("readings", sa.Column("rssi", sa.Float(), nullable=True))
    op.add_column("readings", sa.Column("uptime", sa.Integer(), nullable=True))
    op.add_column("readings", sa.Column("ingest_version", sa.Integer(), nullable=True))

    op.add_column("readings", sa.Column(
        "temperature_est_c", sa.Float(),
        sa.Computed("1.0227 * temperature_c - 4.80506", persisted=True),
    ))
    op.add_column("readings", sa.Column(
        "humidity_est", sa.Float(),
        sa.Computed("LEAST(100.0, GREATEST(0.0, 1.4498 * humidity + 7.022))", persisted=True),
    ))


def downgrade() -> None:
    op.drop_column("readings", "humidity_est")
    op.drop_column("readings", "temperature_est_c")
    op.drop_column("readings", "ingest_version")
    op.drop_column("readings", "uptime")
    op.drop_column("readings", "rssi")
    op.drop_column("readings", "channel_flags")
    op.drop_index("uq_readings_sensor_timestamp", table_name="readings")
    op.create_index("ix_readings_sensor_timestamp", "readings", ["sensor_id", "timestamp"])
    op.create_index("ix_readings_sensor_id", "readings", ["sensor_id"])
    op.create_index("ix_readings_health_status", "readings", ["health_status"])
    op.create_index("ix_readings_aqi_value", "readings", ["aqi_value"])
