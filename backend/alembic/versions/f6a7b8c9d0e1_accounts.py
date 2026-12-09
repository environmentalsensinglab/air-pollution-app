"""accounts: roles, invitations, one-time codes, audit log; drop dead tables

Revision ID: f6a7b8c9d0e1
Revises: e5f6a7b8c9d0
Create Date: 2026-12-09 18:00:00.000000

- users: roles limited to admin/researcher; one account per address whatever
  the letter case; must_change_password and deactivated_at; columns nothing
  used (notification_email, last_login_ip, preferences, api_key_last_used)
  are dropped, so no IP address is kept.
- user_sessions: ip_address and user_agent dropped; sessions are deleted with
  their user.
- New tables one_time_codes (invitation, password-reset and admin-action
  codes, stored hashed) and audit_log.
- The never-used alert and monitored-sensor tables are dropped.

Back up the database before running this (see README).
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'f6a7b8c9d0e1'
down_revision: Union[str, Sequence[str], None] = 'e5f6a7b8c9d0'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- dead tables (alerts and the old monitored-sensor list) -------------
    op.drop_table("email_notification_logs")
    op.drop_table("sensor_alerts")
    op.drop_table("monitored_sensors")

    # --- users ---------------------------------------------------------------
    op.execute("UPDATE users SET email = lower(email)")
    op.execute("UPDATE users SET role = 'researcher' WHERE role NOT IN ('admin', 'researcher')")
    op.drop_index("ix_users_email", table_name="users")
    op.create_index("uq_users_email_lower", "users", [sa.text("lower(email)")], unique=True)
    op.create_check_constraint("ck_users_role", "users", "role IN ('admin', 'researcher')")
    op.add_column("users", sa.Column(
        "must_change_password", sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column("users", sa.Column("deactivated_at", sa.DateTime(timezone=True), nullable=True))
    for column in ("notification_email", "last_login_ip", "preferences", "api_key_last_used"):
        op.drop_column("users", column)

    # --- sessions --------------------------------------------------------------
    op.drop_index("ix_user_sessions_ip_address", table_name="user_sessions")
    op.drop_column("user_sessions", "ip_address")
    op.drop_column("user_sessions", "user_agent")
    op.drop_constraint("user_sessions_user_id_fkey", "user_sessions", type_="foreignkey")
    op.create_foreign_key(
        "user_sessions_user_id_fkey", "user_sessions", "users",
        ["user_id"], ["id"], ondelete="CASCADE",
    )

    # --- one-time codes ----------------------------------------------------------
    op.create_table(
        "one_time_codes",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("user_id", postgresql.UUID(as_uuid=True),
                  sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("purpose", sa.String(20), nullable=False),
        sa.Column("code_hash", sa.String(64), nullable=False, unique=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("used_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.CheckConstraint(
            "purpose IN ('invite', 'password_reset', 'admin_action')",
            name="ck_one_time_codes_purpose",
        ),
    )
    op.create_index("ix_one_time_codes_user_purpose", "one_time_codes", ["user_id", "purpose"])
    op.create_index("ix_one_time_codes_expires_at", "one_time_codes", ["expires_at"])

    # --- audit log ---------------------------------------------------------------
    op.create_table(
        "audit_log",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("actor_user_id", postgresql.UUID(as_uuid=True),
                  sa.ForeignKey("users.id", ondelete="SET NULL"), nullable=True),
        sa.Column("action", sa.String(64), nullable=False),
        sa.Column("target_type", sa.String(32), nullable=True),
        sa.Column("target_id", sa.String(64), nullable=True),
        sa.Column("details", postgresql.JSONB(), nullable=True),
    )
    op.create_index("ix_audit_log_created_at", "audit_log", ["created_at"])
    op.create_index("ix_audit_log_actor", "audit_log", ["actor_user_id"])


def downgrade() -> None:
    op.drop_table("audit_log")
    op.drop_table("one_time_codes")

    op.drop_constraint("user_sessions_user_id_fkey", "user_sessions", type_="foreignkey")
    op.create_foreign_key("user_sessions_user_id_fkey", "user_sessions", "users", ["user_id"], ["id"])
    op.add_column("user_sessions", sa.Column("user_agent", sa.Text(), nullable=True))
    op.add_column("user_sessions", sa.Column(
        "ip_address", sa.String(45), nullable=False, server_default="unknown"))
    op.alter_column("user_sessions", "ip_address", server_default=None)
    op.create_index("ix_user_sessions_ip_address", "user_sessions", ["ip_address", "created_at"])

    op.add_column("users", sa.Column("api_key_last_used", sa.DateTime(timezone=True), nullable=True))
    op.add_column("users", sa.Column("preferences", sa.JSON(), nullable=True))
    op.add_column("users", sa.Column("last_login_ip", sa.String(45), nullable=True))
    op.add_column("users", sa.Column("notification_email", sa.String(255), nullable=True))
    op.drop_column("users", "deactivated_at")
    op.drop_column("users", "must_change_password")
    op.drop_constraint("ck_users_role", "users", type_="check")
    op.drop_index("uq_users_email_lower", table_name="users")
    op.create_index("ix_users_email", "users", ["email"], unique=True)

    op.create_table(
        "monitored_sensors",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("sensor_index", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_polled_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("last_error", sa.String(), nullable=True),
        sa.Column("last_error_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index("ix_monitored_sensors_sensor_index", "monitored_sensors", ["sensor_index"], unique=True)
    op.create_table(
        "sensor_alerts",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("sensor_id", sa.UUID(), sa.ForeignKey("sensors.id"), nullable=False),
        sa.Column("alert_type", sa.String(50), nullable=False),
        sa.Column("severity", sa.String(20), nullable=False),
        sa.Column("title", sa.String(200), nullable=False),
        sa.Column("message", sa.Text(), nullable=False),
        sa.Column("details", sa.JSON(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("notified_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("acknowledged_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("acknowledged_by", sa.UUID(), nullable=True),
        sa.Column("is_resolved", sa.Boolean(), nullable=False),
        sa.Column("resolved_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("resolved_by", sa.UUID(), nullable=True),
        sa.Column("resolution_notes", sa.Text(), nullable=True),
        sa.Column("auto_resolve_after_minutes", sa.Integer(), nullable=True),
        sa.Column("last_occurrence", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_table(
        "email_notification_logs",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("researcher_email", sa.String(255), nullable=False),
        sa.Column("sensor_id", sa.UUID(), sa.ForeignKey("sensors.id"), nullable=True),
        sa.Column("alert_id", sa.UUID(), sa.ForeignKey("sensor_alerts.id"), nullable=True),
        sa.Column("email_type", sa.String(50), nullable=False),
        sa.Column("subject", sa.String(255), nullable=False),
        sa.Column("sent_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("delivery_status", sa.String(20), nullable=False),
        sa.Column("delivery_error", sa.Text(), nullable=True),
        sa.Column("is_throttled_send", sa.Boolean(), nullable=False),
    )
