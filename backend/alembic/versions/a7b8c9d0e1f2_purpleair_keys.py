"""admin: PurpleAir keys stored encrypted

- purpleair_keys: the lab's PurpleAir read keys, encrypted with
  ENCRYPTION_KEY (Fernet). At most one is active; the poller uses it, or
  PURPLEAIR_API_KEY from the environment when none is.
- The never-used key-rotation tables from the first schema are dropped
  (api_key_versions, key_operation_logs, key_rotation_requests).

Revision ID: a7b8c9d0e1f2
Revises: f6a7b8c9d0e1
Create Date: 2026-12-13
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "a7b8c9d0e1f2"
down_revision: Union[str, Sequence[str], None] = "f6a7b8c9d0e1"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.drop_table("key_operation_logs")
    op.drop_table("key_rotation_requests")
    op.drop_table("api_key_versions")

    op.create_table(
        "purpleair_keys",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("label", sa.String(100), nullable=False),
        sa.Column("encrypted_key", sa.Text(), nullable=False, comment="Fernet token (ENCRYPTION_KEY)"),
        sa.Column("key_hint", sa.String(8), nullable=False, comment="Last 4 characters, to tell keys apart"),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_by", sa.UUID(), sa.ForeignKey("users.id", ondelete="SET NULL"), nullable=True),
        sa.Column("last_checked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("last_check_ok", sa.Boolean(), nullable=True),
        sa.Column("deactivated_at", sa.DateTime(timezone=True), nullable=True),
    )
    # At most one active key.
    op.create_index(
        "uq_purpleair_keys_one_active", "purpleair_keys", ["is_active"],
        unique=True, postgresql_where=sa.text("is_active"),
    )


def downgrade() -> None:
    op.drop_index("uq_purpleair_keys_one_active", table_name="purpleair_keys")
    op.drop_table("purpleair_keys")
    # The old tables, as the first schema created them (empty).
    op.create_table('api_key_versions',
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('key_name', sa.String(length=100), nullable=False, comment='Human-readable name for this key'),
    sa.Column('encrypted_api_key', sa.Text(), nullable=False, comment='Fernet-encrypted API key'),
    sa.Column('version_number', sa.Integer(), nullable=False, comment='Sequential version number (1, 2, 3...)'),
    sa.Column('is_active', sa.Boolean(), nullable=False, comment='Key is available for use (current or backup)'),
    sa.Column('is_backup', sa.Boolean(), nullable=False, comment='This is the backup key (previous version)'),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('created_by', sa.UUID(), nullable=True, comment='User who created this key version'),
    sa.Column('first_used', sa.DateTime(timezone=True), nullable=True, comment='When key was first used successfully'),
    sa.Column('last_used', sa.DateTime(timezone=True), nullable=True, comment='When key was last used successfully'),
    sa.Column('usage_count', sa.Integer(), nullable=False, comment='Number of successful API calls with this key'),
    sa.Column('health_status', sa.String(length=20), nullable=False, comment='Key health: healthy, degraded, failed, unknown'),
    sa.Column('last_health_check', sa.DateTime(timezone=True), nullable=True, comment='Last time key health was checked'),
    sa.Column('consecutive_failures', sa.Integer(), nullable=False, comment='Number of consecutive API failures'),
    sa.Column('deactivated_at', sa.DateTime(timezone=True), nullable=True, comment='When key was deactivated'),
    sa.Column('deactivation_reason', sa.String(length=200), nullable=True, comment='Why key was deactivated (rotation, failure, manual)'),
    sa.Column('source', sa.String(length=50), nullable=False, comment='How key was added: manual, rotation, import'),
    sa.Column('notes', sa.Text(), nullable=True, comment='Additional notes about this key version'),
    sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_api_key_versions_active_current', 'api_key_versions', ['is_active', 'is_backup'], unique=False)
    op.create_index(op.f('ix_api_key_versions_created_at'), 'api_key_versions', ['created_at'], unique=False)
    op.create_index('ix_api_key_versions_health_status', 'api_key_versions', ['health_status'], unique=False)
    op.create_index('ix_api_key_versions_last_used', 'api_key_versions', ['last_used'], unique=False)
    op.create_table('key_operation_logs',
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('operation_type', sa.String(length=50), nullable=False, comment='create, rotate, verify, health_check, failover, deactivate'),
    sa.Column('api_key_version_id', sa.UUID(), nullable=True, comment='Related API key version'),
    sa.Column('user_id', sa.UUID(), nullable=True, comment='User who performed the operation'),
    sa.Column('timestamp', sa.DateTime(timezone=True), nullable=False),
    sa.Column('success', sa.Boolean(), nullable=False, comment='Whether operation succeeded'),
    sa.Column('message', sa.Text(), nullable=False, comment='Human-readable description of operation'),
    sa.Column('details', sa.JSON(), nullable=True, comment='Structured operation details and metadata'),
    sa.Column('ip_address', sa.String(length=45), nullable=True, comment='IP address where operation originated'),
    sa.Column('user_agent', sa.Text(), nullable=True, comment='User agent of the request'),
    sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_key_operation_logs_key_version', 'key_operation_logs', ['api_key_version_id'], unique=False)
    op.create_index('ix_key_operation_logs_operation_type', 'key_operation_logs', ['operation_type'], unique=False)
    op.create_index('ix_key_operation_logs_timestamp', 'key_operation_logs', ['timestamp'], unique=False)
    op.create_index('ix_key_operation_logs_user_id', 'key_operation_logs', ['user_id'], unique=False)
    op.create_table('key_rotation_requests',
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('requested_by', sa.UUID(), nullable=False, comment='User who requested the rotation'),
    sa.Column('requested_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('verification_code', sa.String(length=6), nullable=False, comment='6-digit verification code sent via email'),
    sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False, comment='When verification code expires (15 minutes)'),
    sa.Column('status', sa.String(length=20), nullable=False, comment='pending, verified, completed, failed, expired'),
    sa.Column('verification_attempts', sa.Integer(), nullable=False, comment='Number of verification attempts'),
    sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True, comment='When code was successfully verified'),
    sa.Column('new_key_version_id', sa.UUID(), nullable=True, comment='ID of created key version'),
    sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True, comment='When rotation was completed'),
    sa.Column('request_ip', sa.String(length=45), nullable=True, comment='IP address of rotation request'),
    sa.Column('user_agent', sa.Text(), nullable=True, comment='User agent of rotation request'),
    sa.PrimaryKeyConstraint('id')
    )
    op.create_index('ix_key_rotation_expires_at', 'key_rotation_requests', ['expires_at'], unique=False)
    op.create_index(op.f('ix_key_rotation_requests_requested_at'), 'key_rotation_requests', ['requested_at'], unique=False)
    op.create_index(op.f('ix_key_rotation_requests_verification_code'), 'key_rotation_requests', ['verification_code'], unique=False)
    op.create_index('ix_key_rotation_status', 'key_rotation_requests', ['status', 'requested_at'], unique=False)
    op.create_index('ix_key_rotation_verification_code', 'key_rotation_requests', ['verification_code'], unique=False)
