"""
Accounts: users, their login sessions, one-time codes, and the audit log.

Accounts are by invitation only: an administrator invites a researcher by
email, the researcher sets a password through the emailed link. There is no
self-registration. Regular visitors never have an account.

Roles:
- admin: everything a researcher can do, plus managing users (and, from
  step 7c, keys, areas and settings).
- researcher: the research tools (raw fields, export).

Privacy: no IP addresses are stored. Sessions keep only when they started,
were last used and expire. See the privacy policy (mobile/lib/l10n/legal_texts.dart).
"""

import uuid

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Column,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import relationship

from app.core.database import Base
from app.core.time import now_utc

ROLES = ("admin", "researcher")

# Stored instead of a password hash until an invitation is accepted. bcrypt
# never accepts it, so the account cannot log in before then.
NO_PASSWORD = "!"


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        CheckConstraint("role IN ('admin', 'researcher')", name="ck_users_role"),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    email = Column(String(255), nullable=False, comment="Login address, stored lower-case")
    hashed_password = Column(String(255), nullable=False, comment="bcrypt hash, or '!' before the invitation is accepted")
    full_name = Column(String(255), nullable=False)
    organization = Column(String(255), nullable=True)
    role = Column(String(50), nullable=False, default="researcher")

    is_active = Column(Boolean, nullable=False, default=True)
    deactivated_at = Column(DateTime(timezone=True), nullable=True, comment="Set when an admin deactivates the account")
    must_change_password = Column(Boolean, nullable=False, default=False, server_default="false")

    created_at = Column(DateTime(timezone=True), nullable=False, default=now_utc)
    last_login = Column(DateTime(timezone=True), nullable=True)
    password_changed_at = Column(DateTime(timezone=True), nullable=True)

    failed_login_attempts = Column(Integer, nullable=False, default=0)
    locked_until = Column(DateTime(timezone=True), nullable=True)

    def __repr__(self):
        return f"<User id={self.id} role={self.role} active={self.is_active}>"

    @property
    def is_admin(self) -> bool:
        return self.role == "admin"

    @property
    def has_password(self) -> bool:
        return self.hashed_password != NO_PASSWORD

    @property
    def can_log_in(self) -> bool:
        return self.is_active and self.deactivated_at is None and self.has_password

    @property
    def is_locked(self) -> bool:
        return self.locked_until is not None and now_utc() < self.locked_until

    @property
    def status(self) -> str:
        """For the admin's user list: invited, active or deactivated."""
        if self.deactivated_at is not None or not self.is_active:
            return "deactivated"
        return "active" if self.has_password else "invited"


# One account per address, whatever the letter case.
Index("uq_users_email_lower", func.lower(User.email), unique=True)


class UserSession(Base):
    """One login. The access token carries the session id; logging out or
    changing the password ends the session, which makes the token useless."""

    __tablename__ = "user_sessions"
    __table_args__ = (
        Index("ix_user_sessions_user_active", "user_id", "is_active"),
        Index("ix_user_sessions_expires_at", "expires_at"),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    jwt_token_id = Column(String(36), unique=True, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now_utc, index=True)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    last_activity = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    invalidated_at = Column(DateTime(timezone=True), nullable=True)
    invalidation_reason = Column(String(100), nullable=True, comment="logout, password_changed, revoked, deactivated")

    user = relationship("User")

    @property
    def is_expired(self) -> bool:
        return now_utc() >= self.expires_at

    @property
    def is_valid(self) -> bool:
        return self.is_active and not self.is_expired


class OneTimeCode(Base):
    """
    A single-use secret sent by email: an invitation link, a password-reset
    link, or (from step 7c) a confirmation code for a risky admin action.
    Only a hash is stored; the secret itself exists only in the email.
    """

    __tablename__ = "one_time_codes"
    __table_args__ = (
        CheckConstraint(
            "purpose IN ('invite', 'password_reset', 'admin_action')",
            name="ck_one_time_codes_purpose",
        ),
        Index("ix_one_time_codes_user_purpose", "user_id", "purpose"),
        Index("ix_one_time_codes_expires_at", "expires_at"),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    purpose = Column(String(20), nullable=False)
    code_hash = Column(String(64), nullable=False, unique=True, comment="HMAC-SHA256 of the secret")
    created_at = Column(DateTime(timezone=True), nullable=False, default=now_utc)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    used_at = Column(DateTime(timezone=True), nullable=True)
    attempts = Column(Integer, nullable=False, default=0, server_default="0")

    @property
    def is_usable(self) -> bool:
        return self.used_at is None and now_utc() < self.expires_at


class AuditLog(Base):
    """Who did what to which account or setting. No IP addresses, no secrets."""

    __tablename__ = "audit_log"
    __table_args__ = (
        Index("ix_audit_log_created_at", "created_at"),
        Index("ix_audit_log_actor", "actor_user_id"),
    )

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now_utc)
    actor_user_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    action = Column(String(64), nullable=False)
    target_type = Column(String(32), nullable=True)
    target_id = Column(String(64), nullable=True)
    details = Column(JSONB, nullable=True)
