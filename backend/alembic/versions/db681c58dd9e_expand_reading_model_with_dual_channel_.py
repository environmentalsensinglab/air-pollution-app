"""expand reading model with dual-channel ab data and health monitoring

Revision ID: db681c58dd9e
Revises: 
Create Date: 2026-03-18 17:54:08.936656

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'db681c58dd9e'
down_revision: Union[str, Sequence[str], None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    # Add Channel A PM data columns
    op.add_column('readings', sa.Column('pm1.0_atm_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pm2.5_atm_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pm10.0_atm_a', sa.Float(), nullable=True))

    # Add Channel A weather data columns
    op.add_column('readings', sa.Column('temperature_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('humidity_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pressure_a', sa.Float(), nullable=True))

    # Add Channel A particle count columns
    op.add_column('readings', sa.Column('0.3_um_count_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('0.5_um_count_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('1.0_um_count_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('2.5_um_count_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('5.0_um_count_a', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('10.0_um_count_a', sa.Float(), nullable=True))

    # Add Channel B PM data columns
    op.add_column('readings', sa.Column('pm1.0_atm_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pm2.5_atm_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pm10.0_atm_b', sa.Float(), nullable=True))

    # Add Channel B weather data columns
    op.add_column('readings', sa.Column('temperature_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('humidity_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('pressure_b', sa.Float(), nullable=True))

    # Add Channel B particle count columns
    op.add_column('readings', sa.Column('0.3_um_count_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('0.5_um_count_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('1.0_um_count_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('2.5_um_count_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('5.0_um_count_b', sa.Float(), nullable=True))
    op.add_column('readings', sa.Column('10.0_um_count_b', sa.Float(), nullable=True))

    # Add channel health status columns
    op.add_column('readings', sa.Column('channel_a_status', sa.String(20), nullable=True, default='healthy'))
    op.add_column('readings', sa.Column('channel_b_status', sa.String(20), nullable=True, default='healthy'))
    op.add_column('readings', sa.Column('channel_disagreement', sa.Boolean(), nullable=False, default=False))
    op.add_column('readings', sa.Column('channel_disagreement_percent', sa.Float(), nullable=True))

    # Create new indexes for health monitoring
    op.create_index('ix_readings_channel_disagreement', 'readings', ['channel_disagreement'])
    op.create_index('ix_readings_channel_a_status', 'readings', ['channel_a_status'])
    op.create_index('ix_readings_channel_b_status', 'readings', ['channel_b_status'])


def downgrade() -> None:
    """Downgrade schema."""
    # Drop health monitoring indexes
    op.drop_index('ix_readings_channel_b_status', table_name='readings')
    op.drop_index('ix_readings_channel_a_status', table_name='readings')
    op.drop_index('ix_readings_channel_disagreement', table_name='readings')

    # Drop channel health status columns
    op.drop_column('readings', 'channel_disagreement_percent')
    op.drop_column('readings', 'channel_disagreement')
    op.drop_column('readings', 'channel_b_status')
    op.drop_column('readings', 'channel_a_status')

    # Drop Channel B particle count columns
    op.drop_column('readings', '10.0_um_count_b')
    op.drop_column('readings', '5.0_um_count_b')
    op.drop_column('readings', '2.5_um_count_b')
    op.drop_column('readings', '1.0_um_count_b')
    op.drop_column('readings', '0.5_um_count_b')
    op.drop_column('readings', '0.3_um_count_b')

    # Drop Channel B weather data columns
    op.drop_column('readings', 'pressure_b')
    op.drop_column('readings', 'humidity_b')
    op.drop_column('readings', 'temperature_b')

    # Drop Channel B PM data columns
    op.drop_column('readings', 'pm10.0_atm_b')
    op.drop_column('readings', 'pm2.5_atm_b')
    op.drop_column('readings', 'pm1.0_atm_b')

    # Drop Channel A particle count columns
    op.drop_column('readings', '10.0_um_count_a')
    op.drop_column('readings', '5.0_um_count_a')
    op.drop_column('readings', '2.5_um_count_a')
    op.drop_column('readings', '1.0_um_count_a')
    op.drop_column('readings', '0.5_um_count_a')
    op.drop_column('readings', '0.3_um_count_a')

    # Drop Channel A weather data columns
    op.drop_column('readings', 'pressure_a')
    op.drop_column('readings', 'humidity_a')
    op.drop_column('readings', 'temperature_a')

    # Drop Channel A PM data columns
    op.drop_column('readings', 'pm10.0_atm_a')
    op.drop_column('readings', 'pm2.5_atm_a')
    op.drop_column('readings', 'pm1.0_atm_a')
