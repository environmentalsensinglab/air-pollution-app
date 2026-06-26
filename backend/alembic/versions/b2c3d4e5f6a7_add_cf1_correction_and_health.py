"""add cf_1 PM, EPA-corrected PM2.5, confidence, and sensor health columns

Revision ID: b2c3d4e5f6a7
Revises: af91a46e9e06
Create Date: 2026-06-24 00:00:00.000000

Adds the fields required to (a) reproduce PurpleAir's US EPA AQI (cf_1 PM +
humidity correction) and (b) flag anomalous/unhealthy sensors.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'b2c3d4e5f6a7'
down_revision: Union[str, Sequence[str], None] = 'af91a46e9e06'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


# (db_column_name, type) for the new columns
_CF1_COLUMNS = [
    "pm1.0_cf_1_a", "pm2.5_cf_1_a", "pm10.0_cf_1_a",
    "pm1.0_cf_1_b", "pm2.5_cf_1_b", "pm10.0_cf_1_b",
    "pm1.0_cf_1", "pm2.5_cf_1", "pm10.0_cf_1",
]


def upgrade() -> None:
    """Upgrade schema."""
    for col in _CF1_COLUMNS:
        op.add_column("readings", sa.Column(col, sa.Float(), nullable=True))

    op.add_column("readings", sa.Column("pm2_5_corrected", sa.Float(), nullable=True))
    op.add_column("readings", sa.Column("confidence", sa.Float(), nullable=True))
    op.add_column("readings", sa.Column("health_status", sa.String(length=20), nullable=True))
    op.add_column("readings", sa.Column("health_reason", sa.String(length=200), nullable=True))
    op.create_index("ix_readings_health_status", "readings", ["health_status"], unique=False)


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_index("ix_readings_health_status", table_name="readings")
    op.drop_column("readings", "health_reason")
    op.drop_column("readings", "health_status")
    op.drop_column("readings", "confidence")
    op.drop_column("readings", "pm2_5_corrected")
    for col in reversed(_CF1_COLUMNS):
        op.drop_column("readings", col)
