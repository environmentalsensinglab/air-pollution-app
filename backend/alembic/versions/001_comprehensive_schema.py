"""Add dual-channel support and comprehensive authentication system

Revision ID: 001_comprehensive_schema
Revises:
Create Date: 2024-01-01 10:00:00.000000

This migration adds:
1. Dual-channel A/B fields to readings table for PurpleAir sensor monitoring
2. User authentication and session management tables
3. Alert management system for sensor health monitoring
4. API key management with encryption and versioning support
5. Comprehensive security and auditing features

BREAKING CHANGES:
- Expands readings table with 30+ new columns for A/B channel data
- Adds authentication requirement for admin endpoints
- Introduces new alert and notification system

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql
import uuid


# revision identifiers, used by Alembic.
revision = '001_comprehensive_schema'
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    """Add all new schema changes for comprehensive air quality monitoring system."""

    # Create users table for authentication
    op.create_table('users',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('email', sa.String(length=255), nullable=False),
        sa.Column('hashed_password', sa.String(length=255), nullable=False),
        sa.Column('full_name', sa.String(length=255), nullable=False),
        sa.Column('role', sa.String(length=50), nullable=False),
        sa.Column('notification_email', sa.String(length=255), nullable=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, default=True),
        sa.Column('email_verified', sa.Boolean(), nullable=False, default=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('last_login', sa.DateTime(timezone=True), nullable=True),
        sa.Column('last_login_ip', sa.String(length=45), nullable=True),
        sa.Column('failed_login_attempts', sa.Integer(), nullable=False, default=0),
        sa.Column('locked_until', sa.DateTime(timezone=True), nullable=True),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('email')
    )
    op.create_index('ix_users_email', 'users', ['email'], unique=True)
    op.create_index('ix_users_role', 'users', ['role'])

    # Create user sessions table for JWT session management
    op.create_table('user_sessions',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('user_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column('jwt_token_id', sa.String(length=255), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('last_activity', sa.DateTime(timezone=True), nullable=False),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('is_active', sa.Boolean(), nullable=False, default=True),
        sa.Column('ip_address', sa.String(length=45), nullable=True),
        sa.Column('user_agent', sa.Text(), nullable=True),
        sa.Column('invalidated_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('invalidation_reason', sa.String(length=100), nullable=True),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_user_sessions_user_id', 'user_sessions', ['user_id'])
    op.create_index('ix_user_sessions_jwt_token_id', 'user_sessions', ['jwt_token_id'])
    op.create_index('ix_user_sessions_expires_at', 'user_sessions', ['expires_at'])

    # Create API key management tables
    op.create_table('api_key_versions',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('key_name', sa.String(length=100), nullable=False, default='PurpleAir API Key'),
        sa.Column('encrypted_api_key', sa.Text(), nullable=False),
        sa.Column('version_number', sa.Integer(), nullable=False),
        sa.Column('is_active', sa.Boolean(), nullable=False, default=True),
        sa.Column('is_backup', sa.Boolean(), nullable=False, default=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('created_by', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('first_used', sa.DateTime(timezone=True), nullable=True),
        sa.Column('last_used', sa.DateTime(timezone=True), nullable=True),
        sa.Column('usage_count', sa.Integer(), nullable=False, default=0),
        sa.Column('health_status', sa.String(length=20), nullable=False, default='unknown'),
        sa.Column('last_health_check', sa.DateTime(timezone=True), nullable=True),
        sa.Column('consecutive_failures', sa.Integer(), nullable=False, default=0),
        sa.Column('deactivated_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('deactivation_reason', sa.String(length=200), nullable=True),
        sa.Column('source', sa.String(length=50), nullable=False, default='manual'),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_api_key_versions_active_current', 'api_key_versions', ['is_active', 'is_backup'])
    op.create_index('ix_api_key_versions_created_at', 'api_key_versions', ['created_at'])
    op.create_index('ix_api_key_versions_last_used', 'api_key_versions', ['last_used'])
    op.create_index('ix_api_key_versions_health_status', 'api_key_versions', ['health_status'])

    # Create key rotation requests table
    op.create_table('key_rotation_requests',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('requested_by', postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column('requested_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('verification_code', sa.String(length=6), nullable=False),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False, default='pending'),
        sa.Column('verification_attempts', sa.Integer(), nullable=False, default=0),
        sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('new_key_version_id', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('request_ip', sa.String(length=45), nullable=True),
        sa.Column('user_agent', sa.Text(), nullable=True),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_key_rotation_verification_code', 'key_rotation_requests', ['verification_code'])
    op.create_index('ix_key_rotation_expires_at', 'key_rotation_requests', ['expires_at'])
    op.create_index('ix_key_rotation_status', 'key_rotation_requests', ['status', 'created_at'])

    # Create key operation logs table
    op.create_table('key_operation_logs',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('operation_type', sa.String(length=50), nullable=False),
        sa.Column('api_key_version_id', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('user_id', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('timestamp', sa.DateTime(timezone=True), nullable=False),
        sa.Column('success', sa.Boolean(), nullable=False),
        sa.Column('message', sa.Text(), nullable=False),
        sa.Column('details', postgresql.JSON(astext_type=sa.Text()), nullable=True),
        sa.Column('ip_address', sa.String(length=45), nullable=True),
        sa.Column('user_agent', sa.Text(), nullable=True),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_key_operation_logs_timestamp', 'key_operation_logs', ['timestamp'])
    op.create_index('ix_key_operation_logs_operation_type', 'key_operation_logs', ['operation_type'])
    op.create_index('ix_key_operation_logs_key_version', 'key_operation_logs', ['api_key_version_id'])
    op.create_index('ix_key_operation_logs_user_id', 'key_operation_logs', ['user_id'])

    # Create sensor alerts table
    op.create_table('sensor_alerts',
        sa.Column('id', postgresql.UUID(as_uuid=True), nullable=False, default=uuid.uuid4),
        sa.Column('sensor_id', postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column('alert_type', sa.String(length=50), nullable=False),
        sa.Column('severity', sa.String(length=20), nullable=False),
        sa.Column('title', sa.String(length=200), nullable=False),
        sa.Column('message', sa.Text(), nullable=False),
        sa.Column('details', postgresql.JSON(astext_type=sa.Text()), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('acknowledged_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('acknowledged_by', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('is_resolved', sa.Boolean(), nullable=False, default=False),
        sa.Column('resolved_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('resolved_by', postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column('resolution_notes', sa.Text(), nullable=True),
        sa.Column('notification_sent', sa.Boolean(), nullable=False, default=False),
        sa.Column('notification_sent_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('last_occurrence', sa.DateTime(timezone=True), nullable=True),
        sa.Column('occurrence_count', sa.Integer(), nullable=False, default=1),
        sa.ForeignKeyConstraint(['sensor_id'], ['sensors.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_sensor_alerts_sensor_id', 'sensor_alerts', ['sensor_id'])
    op.create_index('ix_sensor_alerts_alert_type', 'sensor_alerts', ['alert_type'])
    op.create_index('ix_sensor_alerts_severity', 'sensor_alerts', ['severity'])
    op.create_index('ix_sensor_alerts_created_at', 'sensor_alerts', ['created_at'])
    op.create_index('ix_sensor_alerts_is_resolved', 'sensor_alerts', ['is_resolved'])

    # Add dual-channel columns to existing readings table
    # These are the major breaking changes for dual-channel support

    # === CHANNEL A DATA (Raw values from Channel A) ===
    op.add_column('readings', sa.Column('pm1_0_atm_a', sa.Float(), nullable=True,
                  comment='PM1.0 atmospheric corrected (µg/m³) - Channel A'))
    op.add_column('readings', sa.Column('pm2_5_atm_a', sa.Float(), nullable=True,
                  comment='PM2.5 atmospheric corrected (µg/m³) - Channel A'))
    op.add_column('readings', sa.Column('pm10_0_atm_a', sa.Float(), nullable=True,
                  comment='PM10.0 atmospheric corrected (µg/m³) - Channel A'))
    op.add_column('readings', sa.Column('temperature_a', sa.Float(), nullable=True,
                  comment='Temperature Celsius - Channel A'))
    op.add_column('readings', sa.Column('humidity_a', sa.Float(), nullable=True,
                  comment='Relative humidity (%) - Channel A'))
    op.add_column('readings', sa.Column('pressure_a', sa.Float(), nullable=True,
                  comment='Atmospheric pressure (hPa) - Channel A'))

    # Particle counts - Channel A
    op.add_column('readings', sa.Column('particles_03_a', sa.Float(), nullable=True,
                  comment='0.3µm particle count - Channel A'))
    op.add_column('readings', sa.Column('particles_05_a', sa.Float(), nullable=True,
                  comment='0.5µm particle count - Channel A'))
    op.add_column('readings', sa.Column('particles_10_a', sa.Float(), nullable=True,
                  comment='1.0µm particle count - Channel A'))
    op.add_column('readings', sa.Column('particles_25_a', sa.Float(), nullable=True,
                  comment='2.5µm particle count - Channel A'))
    op.add_column('readings', sa.Column('particles_50_a', sa.Float(), nullable=True,
                  comment='5.0µm particle count - Channel A'))
    op.add_column('readings', sa.Column('particles_100_a', sa.Float(), nullable=True,
                  comment='10.0µm particle count - Channel A'))

    # === CHANNEL B DATA (Raw values from Channel B) ===
    op.add_column('readings', sa.Column('pm1_0_atm_b', sa.Float(), nullable=True,
                  comment='PM1.0 atmospheric corrected (µg/m³) - Channel B'))
    op.add_column('readings', sa.Column('pm2_5_atm_b', sa.Float(), nullable=True,
                  comment='PM2.5 atmospheric corrected (µg/m³) - Channel B'))
    op.add_column('readings', sa.Column('pm10_0_atm_b', sa.Float(), nullable=True,
                  comment='PM10.0 atmospheric corrected (µg/m³) - Channel B'))
    op.add_column('readings', sa.Column('temperature_b', sa.Float(), nullable=True,
                  comment='Temperature Celsius - Channel B'))
    op.add_column('readings', sa.Column('humidity_b', sa.Float(), nullable=True,
                  comment='Relative humidity (%) - Channel B'))
    op.add_column('readings', sa.Column('pressure_b', sa.Float(), nullable=True,
                  comment='Atmospheric pressure (hPa) - Channel B'))

    # Particle counts - Channel B
    op.add_column('readings', sa.Column('particles_03_b', sa.Float(), nullable=True,
                  comment='0.3µm particle count - Channel B'))
    op.add_column('readings', sa.Column('particles_05_b', sa.Float(), nullable=True,
                  comment='0.5µm particle count - Channel B'))
    op.add_column('readings', sa.Column('particles_10_b', sa.Float(), nullable=True,
                  comment='1.0µm particle count - Channel B'))
    op.add_column('readings', sa.Column('particles_25_b', sa.Float(), nullable=True,
                  comment='2.5µm particle count - Channel B'))
    op.add_column('readings', sa.Column('particles_50_b', sa.Float(), nullable=True,
                  comment='5.0µm particle count - Channel B'))
    op.add_column('readings', sa.Column('particles_100_b', sa.Float(), nullable=True,
                  comment='10.0µm particle count - Channel B'))

    # === COMPUTED AVERAGES (for display and AQI calculation) ===
    op.add_column('readings', sa.Column('pm1_0_avg', sa.Float(), nullable=True,
                  comment='PM1.0 average of A+B channels (µg/m³)'))
    op.add_column('readings', sa.Column('pm2_5_avg', sa.Float(), nullable=True,
                  comment='PM2.5 average of A+B channels (µg/m³)'))
    op.add_column('readings', sa.Column('pm10_0_avg', sa.Float(), nullable=True,
                  comment='PM10.0 average of A+B channels (µg/m³)'))
    op.add_column('readings', sa.Column('temperature_avg', sa.Float(), nullable=True,
                  comment='Temperature average of A+B channels (°C)'))
    op.add_column('readings', sa.Column('humidity_avg', sa.Float(), nullable=True,
                  comment='Humidity average of A+B channels (%)'))
    op.add_column('readings', sa.Column('pressure_avg', sa.Float(), nullable=True,
                  comment='Pressure average of A+B channels (hPa)'))

    # === CHANNEL HEALTH STATUS ===
    op.add_column('readings', sa.Column('channel_a_status', sa.String(length=20), nullable=True, default='healthy',
                  comment='Channel A health status: healthy, degraded, failed, missing'))
    op.add_column('readings', sa.Column('channel_b_status', sa.String(length=20), nullable=True, default='healthy',
                  comment='Channel B health status: healthy, degraded, failed, missing'))
    op.add_column('readings', sa.Column('channel_disagreement', sa.Boolean(), nullable=False, default=False,
                  comment='True if A/B channels differ by >25% (indicates sensor issue)'))
    op.add_column('readings', sa.Column('disagreement_percentage', sa.Float(), nullable=True,
                  comment='Percentage difference between A and B channels'))

    # === PURPLEAIR METADATA ===
    op.add_column('readings', sa.Column('last_seen', sa.DateTime(timezone=True), nullable=True,
                  comment='PurpleAir last_seen timestamp (indicates if sensor is online)'))
    op.add_column('readings', sa.Column('uptime', sa.Integer(), nullable=True,
                  comment='Sensor uptime in seconds'))
    op.add_column('readings', sa.Column('rssi', sa.Integer(), nullable=True,
                  comment='WiFi signal strength (dBm)'))
    op.add_column('readings', sa.Column('memory', sa.Integer(), nullable=True,
                  comment='Free heap memory (bytes)'))

    # Add indexes for channel health queries
    op.create_index('ix_readings_channel_a_status', 'readings', ['channel_a_status'])
    op.create_index('ix_readings_channel_b_status', 'readings', ['channel_b_status'])
    op.create_index('ix_readings_channel_disagreement', 'readings', ['channel_disagreement'])
    op.create_index('ix_readings_last_seen', 'readings', ['last_seen'])

    # Rename existing PM2.5 column to maintain backward compatibility
    # The existing pm2_5 column becomes the "primary" value for AQI calculation
    op.execute("COMMENT ON COLUMN readings.pm2_5 IS 'Primary PM2.5 value for AQI calculation (typically average of A+B)';")


def downgrade() -> None:
    """Remove all schema changes - WARNING: This will delete data!"""

    # Remove new indexes
    op.drop_index('ix_readings_last_seen', table_name='readings')
    op.drop_index('ix_readings_channel_disagreement', table_name='readings')
    op.drop_index('ix_readings_channel_b_status', table_name='readings')
    op.drop_index('ix_readings_channel_a_status', table_name='readings')

    # Remove added columns from readings table
    columns_to_remove = [
        # PurpleAir metadata
        'memory', 'rssi', 'uptime', 'last_seen',

        # Channel health
        'disagreement_percentage', 'channel_disagreement', 'channel_b_status', 'channel_a_status',

        # Computed averages
        'pressure_avg', 'humidity_avg', 'temperature_avg', 'pm10_0_avg', 'pm2_5_avg', 'pm1_0_avg',

        # Channel B particle counts
        'particles_100_b', 'particles_50_b', 'particles_25_b', 'particles_10_b', 'particles_05_b', 'particles_03_b',

        # Channel B environmental
        'pressure_b', 'humidity_b', 'temperature_b', 'pm10_0_atm_b', 'pm2_5_atm_b', 'pm1_0_atm_b',

        # Channel A particle counts
        'particles_100_a', 'particles_50_a', 'particles_25_a', 'particles_10_a', 'particles_05_a', 'particles_03_a',

        # Channel A environmental
        'pressure_a', 'humidity_a', 'temperature_a', 'pm10_0_atm_a', 'pm2_5_atm_a', 'pm1_0_atm_a',
    ]

    for column in columns_to_remove:
        op.drop_column('readings', column)

    # Drop all new tables (WARNING: This deletes all data!)
    op.drop_table('sensor_alerts')
    op.drop_table('key_operation_logs')
    op.drop_table('key_rotation_requests')
    op.drop_table('api_key_versions')
    op.drop_table('user_sessions')
    op.drop_table('users')