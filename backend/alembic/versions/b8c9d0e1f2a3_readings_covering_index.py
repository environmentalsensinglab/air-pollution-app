"""Readings: the (sensor_id, timestamp) unique index also carries the graphed values

Graphs and averages read only a few columns of each reading. With those
columns in the index, PostgreSQL answers them from the index alone instead of
fetching every row from the table, where one sensor's readings are spread over
a page each (measured on a year of 25 sensors: 106,000 pages read for one
sensor's year before, 1,300 after; 171 ms to 55 ms). The old index is replaced,
not joined, so there is still one index to keep up on insert.

Revision ID: b8c9d0e1f2a3
Revises: a7b8c9d0e1f2
"""
from typing import Sequence, Union

from alembic import op

revision: str = "b8c9d0e1f2a3"
down_revision: Union[str, Sequence[str], None] = "a7b8c9d0e1f2"
branch_labels = None
depends_on = None

# The columns /readings/aggregate and the research averages read.
COVERED = ('"pm2.5"', '"pm10.0"', '"pm1.0"', "temperature_est_c", "humidity_est",
           "pressure", "health_status")


def upgrade() -> None:
    op.execute(
        "CREATE UNIQUE INDEX uq_readings_sensor_timestamp_new ON readings (sensor_id, timestamp) "
        f"INCLUDE ({', '.join(COVERED)})"
    )
    op.execute("DROP INDEX uq_readings_sensor_timestamp")
    op.execute("ALTER INDEX uq_readings_sensor_timestamp_new RENAME TO uq_readings_sensor_timestamp")


def downgrade() -> None:
    op.execute("CREATE UNIQUE INDEX uq_readings_sensor_timestamp_old ON readings (sensor_id, timestamp)")
    op.execute("DROP INDEX uq_readings_sensor_timestamp")
    op.execute("ALTER INDEX uq_readings_sensor_timestamp_old RENAME TO uq_readings_sensor_timestamp")
