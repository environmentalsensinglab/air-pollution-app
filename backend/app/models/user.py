"""
User Database Model

Implements user authentication for the sensor monitoring system.
Designed for researcher access with role-based permissions.

USER ROLES:
- researcher: Full access to sensors, data, alerts, and configuration
- public: Limited access to public sensor data (future extension)

AUTHENTICATION:
- JWT token-based authentication
- BCrypt password hashing for security
- Session management for tracking active users

SINGLE RESEARCHER MODEL:
Per user specifications, designed for one main researcher account
that multiple people can access with the same credentials.
Password sharing is discouraged but supported for small teams.
"""

import uuid
from datetime import datetime
from sqlalchemy import Column, String, DateTime, Boolean, Text, Integer, ForeignKey, Index, JSON
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class User(Base):
    """
    User model for researcher authentication.

    SECURITY FEATURES:
    - Passwords stored as BCrypt hashes (never plaintext)
    - Account lockout after failed login attempts
    - Last login tracking for security auditing
    - Role-based access control

    RESEARCHER-SPECIFIC FEATURES:
    - Notification email (where to send alerts)
    - API access tracking
    """
    __tablename__ = "users"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # === BASIC USER INFO ===
    email = Column(
        String(255),
        unique=True,
        nullable=False,
        index=True,
        comment="Email address (used for login and notifications)"
    )

    # Password stored as BCrypt hash
    hashed_password = Column(
        String(255),
        nullable=False,
        comment="BCrypt-hashed password (never store plaintext!)"
    )

    full_name = Column(
        String(255),
        nullable=False,
        comment="Full name for display purposes"
    )

    # === ACCESS CONTROL ===
    role = Column(
        String(50),
        nullable=False,
        default="researcher",
        comment="User role: researcher, public (future), admin (future)"
    )

    is_active = Column(
        Boolean,
        nullable=False,
        default=True,
        comment="Account is active and can log in"
    )

    # === RESEARCHER-SPECIFIC FIELDS ===
    notification_email = Column(
        String(255),
        nullable=True,
        comment="Email for sensor alerts (can differ from login email)"
    )

    # Organization/affiliation for multi-researcher setups
    organization = Column(
        String(255),
        nullable=True,
        comment="University, research institution, or organization"
    )

    # === AUDIT FIELDS ===
    created_at = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,
        comment="When account was created"
    )

    last_login = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When user last successfully logged in"
    )

    last_login_ip = Column(
        String(45),  # IPv6 max length
        nullable=True,
        comment="IP address of last successful login"
    )

    # === SECURITY FIELDS ===
    failed_login_attempts = Column(
        Integer,
        nullable=False,
        default=0,
        comment="Number of consecutive failed login attempts"
    )

    locked_until = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="Account locked until this time (NULL if not locked)"
    )

    password_changed_at = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When password was last changed"
    )

    # === PREFERENCES ===
    preferences = Column(
        JSON,
        nullable=True,
        comment="User preferences (email frequency, dashboard settings, etc.)"
    )

    # === API ACCESS TRACKING ===
    api_key_last_used = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When API key was last used for PurpleAir requests"
    )

    def __repr__(self):
        return f"<User id={self.id} email={self.email} role={self.role} active={self.is_active}>"

    @property
    def is_researcher(self) -> bool:
        """Check if user has researcher role"""
        return self.role == "researcher"

    @property
    def is_locked(self) -> bool:
        """Check if account is currently locked"""
        if not self.locked_until:
            return False
        return datetime.utcnow() < self.locked_until

    @property
    def notification_target(self) -> str:
        """Get email address for notifications (notification_email or fallback to login email)"""
        return self.notification_email or self.email

    def can_access_feature(self, feature: str) -> bool:
        """
        Check if user can access a specific feature.

        Args:
            feature: Feature name (e.g., "sensor_management", "alerts", "api_config")

        Returns:
            True if user has access, False otherwise
        """
        if not self.is_active or self.is_locked:
            return False

        # Define feature permissions by role
        researcher_features = {
            "sensor_management",
            "view_sensors",
            "view_readings",
            "view_alerts",
            "manage_alerts",
            "view_api_config",
            "download_data",
            "dashboard",
            "health_monitoring"
        }

        public_features = {
            "view_sensors",
            "view_readings",  # Limited subset
        }

        if self.role == "researcher":
            return feature in researcher_features
        elif self.role == "public":
            return feature in public_features
        else:
            return False


class UserSession(Base):
    """
    Track active user sessions for security and analytics.

    PURPOSE:
    - Monitor concurrent logins
    - Detect suspicious activity (multiple IPs)
    - Provide session management for researchers

    JWT TOKENS:
    This table supplements JWT tokens by tracking session metadata.
    JWT tokens contain user_id and session_id for validation.
    """
    __tablename__ = "user_sessions"

    __table_args__ = (
        # Security queries: "Sessions for user X", "Active sessions"
        Index('ix_user_sessions_user_active', 'user_id', 'is_active'),

        # Cleanup queries: "Expired sessions to clean up"
        Index('ix_user_sessions_expires_at', 'expires_at'),

        # Security monitoring: "Sessions from IP X"
        Index('ix_user_sessions_ip_address', 'ip_address', 'created_at'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # Link to user
    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id"),
        nullable=False,
        index=True
    )

    # Session metadata
    jwt_token_id = Column(
        String(36),  # Corresponds to JWT "jti" claim
        unique=True,
        nullable=False,
        comment="JWT token ID for token blacklisting"
    )

    ip_address = Column(
        String(45),  # IPv6 max length
        nullable=False,
        comment="IP address session was created from"
    )

    user_agent = Column(
        Text,
        nullable=True,
        comment="Browser/client user agent string"
    )

    # Session lifecycle
    created_at = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,
        index=True
    )

    expires_at = Column(
        DateTime(timezone=True),
        nullable=False,
        comment="When session expires (must be renewed)"
    )

    last_activity = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="Last API request using this session"
    )

    is_active = Column(
        Boolean,
        nullable=False,
        default=True,
        comment="Session is valid and can be used"
    )

    # Session termination
    invalidated_at = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When session was explicitly invalidated (logout)"
    )

    invalidation_reason = Column(
        String(100),
        nullable=True,
        comment="Why session was invalidated: logout, timeout, security, admin"
    )

    # Relationships
    user = relationship("User")

    def __repr__(self):
        return (
            f"<UserSession id={self.id} "
            f"user_id={self.user_id} "
            f"active={self.is_active} "
            f"expires_at={self.expires_at}>"
        )

    @property
    def is_expired(self) -> bool:
        """Check if session has expired"""
        return datetime.utcnow() > self.expires_at

    @property
    def is_valid(self) -> bool:
        """Check if session is valid (active and not expired)"""
        return self.is_active and not self.is_expired