"""add 10-minute averaged PM2.5 columns (US EPA AQI input)

Revision ID: c3d4e5f6a7b8
Revises: b2c3d4e5f6a7
Create Date: 2026-06-24 12:00:00.000000

PurpleAir's map applies the US EPA correction to the time-averaged (10-minute)
ATM PM2.5, not the real-time cf_1 value. The Groups /members endpoint does NOT
expose 10-minute fields, so we compute the 10-minute window average ourselves
from the real-time atm readings and store it here.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c3d4e5f6a7b8'
down_revision: Union[str, Sequence[str], None] = 'b2c3d4e5f6a7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("readings", sa.Column("pm2.5_10minute", sa.Float(), nullable=True))


def downgrade() -> None:
    op.drop_column("readings", "pm2.5_10minute")
