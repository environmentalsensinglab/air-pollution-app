"""
API Key Management Model

Implements secure API key management with versioning, rotation, and backup features.
Handles PurpleAir API key storage and rotation with automatic fallback capabilities.

USER SPECIFICATIONS:
- Partial visibility of API key in UI
- Email delivery of full API key on request
- 6-digit code verification for key changes
- Keep old key as backup during rotation
- Automatic fallback if new key fails
- Email notifications for key operations

KEY FEATURES:
- API key versioning and rotation
- Secure masking for display
- Verification codes with expiration
- Automatic backup and rollback
- Audit trail for security
- Error detection and recovery

SECURITY DESIGN:
- API keys encrypted at rest
- Verification codes expire after 15 minutes
- Audit logging for all key operations
- Role-based access control
- Automatic key health monitoring
"""

import uuid
import secrets
import string
from datetime import datetime, timedelta
from typing import Optional
from sqlalchemy import Column, String, DateTime, Boolean, Text, Integer, Index, JSON
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class APIKeyVersion(Base):
    """
    Stores versioned API keys with backup and rotation support.

    PURPOSE:
    - Track multiple versions of PurpleAir API key
    - Support automatic fallback during key rotation
    - Maintain audit trail of key changes

    VERSIONING STRATEGY:
    - Current key: is_active=True, is_backup=False
    - Backup key: is_active=True, is_backup=True (previous version)
    - Historical keys: is_active=False (archived)

    SECURITY FEATURES:
    - Keys are encrypted using Fernet symmetric encryption
    - Partial masking for UI display
    - Automatic health monitoring
    """
    __tablename__ = "api_key_versions"

    __table_args__ = (
        # Key management queries
        Index('ix_api_key_versions_active_current', 'is_active', 'is_backup'),
        Index('ix_api_key_versions_created_at', 'created_at'),

        # Health monitoring queries
        Index('ix_api_key_versions_last_used', 'last_used'),
        Index('ix_api_key_versions_health_status', 'health_status'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # Key identification
    key_name = Column(
        String(100),
        nullable=False,
        default="PurpleAir API Key",
        comment="Human-readable name for this key"
    )

    # Encrypted API key (never store plaintext!)
    encrypted_api_key = Column(
        Text,
        nullable=False,
        comment="Fernet-encrypted API key"
    )

    # Version management
    version_number = Column(
        Integer,
        nullable=False,
        comment="Sequential version number (1, 2, 3...)"
    )

    is_active = Column(
        Boolean,
        nullable=False,
        default=True,
        comment="Key is available for use (current or backup)"
    )

    is_backup = Column(
        Boolean,
        nullable=False,
        default=False,
        comment="This is the backup key (previous version)"
    )

    # Key lifecycle
    created_at = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,
        index=True
    )

    created_by = Column(
        UUID(as_uuid=True),
        nullable=True,
        comment="User who created this key version"
    )

    # Usage tracking
    first_used = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When key was first used successfully"
    )

    last_used = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When key was last used successfully"
    )

    usage_count = Column(
        Integer,
        nullable=False,
        default=0,
        comment="Number of successful API calls with this key"
    )

    # Health monitoring
    health_status = Column(
        String(20),
        nullable=False,
        default="unknown",
        comment="Key health: healthy, degraded, failed, unknown"
    )

    last_health_check = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="Last time key health was checked"
    )

    consecutive_failures = Column(
        Integer,
        nullable=False,
        default=0,
        comment="Number of consecutive API failures"
    )

    # Key deactivation
    deactivated_at = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When key was deactivated"
    )

    deactivation_reason = Column(
        String(200),
        nullable=True,
        comment="Why key was deactivated (rotation, failure, manual)"
    )

    # Additional metadata
    source = Column(
        String(50),
        nullable=False,
        default="manual",
        comment="How key was added: manual, rotation, import"
    )

    notes = Column(
        Text,
        nullable=True,
        comment="Additional notes about this key version"
    )

    def __repr__(self):
        return (
            f"<APIKeyVersion id={self.id} "
            f"version={self.version_number} "
            f"active={self.is_active} "
            f"backup={self.is_backup} "
            f"health={self.health_status}>"
        )

    @property
    def masked_key(self) -> str:
        """Return partially masked key for UI display"""
        # This would be implemented in the service layer after decryption
        return "PURP********XXXX"

    @property
    def age_days(self) -> int:
        """Age of this key version in days"""
        return (datetime.utcnow() - self.created_at).days

    @property
    def is_healthy(self) -> bool:
        """Check if key is considered healthy"""
        return self.health_status == "healthy"

    @property
    def needs_health_check(self) -> bool:
        """Check if key needs health monitoring"""
        if not self.last_health_check:
            return True
        return datetime.utcnow() - self.last_health_check > timedelta(hours=1)


class KeyRotationRequest(Base):
    """
    Tracks API key rotation requests with security verification.

    PURPOSE:
    - Implement 6-digit verification code system
    - Track rotation attempts for security auditing
    - Support multi-step key update process

    WORKFLOW:
    1. Request rotation → Generate verification code
    2. Send code to researcher email
    3. Verify code → Allow new key entry
    4. Create new key version with backup
    5. Monitor new key health → Rollback if needed
    """
    __tablename__ = "key_rotation_requests"

    __table_args__ = (
        # Security monitoring queries
        Index('ix_key_rotation_verification_code', 'verification_code'),
        Index('ix_key_rotation_expires_at', 'expires_at'),
        Index('ix_key_rotation_status', 'status', 'requested_at'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # Request tracking
    requested_by = Column(
        UUID(as_uuid=True),
        nullable=False,
        comment="User who requested the rotation"
    )

    requested_at = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,
        index=True
    )

    # Security verification
    verification_code = Column(
        String(6),
        nullable=False,
        index=True,
        comment="6-digit verification code sent via email"
    )

    expires_at = Column(
        DateTime(timezone=True),
        nullable=False,
        comment="When verification code expires (15 minutes)"
    )

    # Request status
    status = Column(
        String(20),
        nullable=False,
        default="pending",
        comment="pending, verified, completed, failed, expired"
    )

    # Verification tracking
    verification_attempts = Column(
        Integer,
        nullable=False,
        default=0,
        comment="Number of verification attempts"
    )

    verified_at = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When code was successfully verified"
    )

    # Completion tracking
    new_key_version_id = Column(
        UUID(as_uuid=True),
        nullable=True,
        comment="ID of created key version"
    )

    completed_at = Column(
        DateTime(timezone=True),
        nullable=True,
        comment="When rotation was completed"
    )

    # Security metadata
    request_ip = Column(
        String(45),
        nullable=True,
        comment="IP address of rotation request"
    )

    user_agent = Column(
        Text,
        nullable=True,
        comment="User agent of rotation request"
    )

    def __repr__(self):
        return (
            f"<KeyRotationRequest id={self.id} "
            f"status={self.status} "
            f"expires_at={self.expires_at}>"
        )

    @property
    def is_expired(self) -> bool:
        """Check if verification code has expired"""
        return datetime.utcnow() > self.expires_at

    @property
    def can_verify(self) -> bool:
        """Check if request can be verified"""
        return (
            self.status == "pending" and
            not self.is_expired and
            self.verification_attempts < 3
        )

    @classmethod
    def generate_verification_code(cls) -> str:
        """Generate secure 6-digit verification code"""
        return ''.join(secrets.choice(string.digits) for _ in range(6))


class KeyOperationLog(Base):
    """
    Audit log for all API key operations.

    PURPOSE:
    - Security audit trail
    - Debugging key issues
    - Compliance logging
    - Usage analytics

    LOGGED OPERATIONS:
    - Key creation, rotation, deactivation
    - Verification code generation/validation
    - Key health status changes
    - Automatic failover events
    """
    __tablename__ = "key_operation_logs"

    __table_args__ = (
        # Audit queries
        Index('ix_key_operation_logs_timestamp', 'timestamp'),
        Index('ix_key_operation_logs_operation_type', 'operation_type'),
        Index('ix_key_operation_logs_key_version', 'api_key_version_id'),
        Index('ix_key_operation_logs_user_id', 'user_id'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # Operation identification
    operation_type = Column(
        String(50),
        nullable=False,
        comment="create, rotate, verify, health_check, failover, deactivate"
    )

    api_key_version_id = Column(
        UUID(as_uuid=True),
        nullable=True,
        comment="Related API key version"
    )

    user_id = Column(
        UUID(as_uuid=True),
        nullable=True,
        comment="User who performed the operation"
    )

    # Operation details
    timestamp = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,
        index=True
    )

    success = Column(
        Boolean,
        nullable=False,
        comment="Whether operation succeeded"
    )

    message = Column(
        Text,
        nullable=False,
        comment="Human-readable description of operation"
    )

    # Technical details
    details = Column(
        JSON,
        nullable=True,
        comment="Structured operation details and metadata"
    )

    # Security context
    ip_address = Column(
        String(45),
        nullable=True,
        comment="IP address where operation originated"
    )

    user_agent = Column(
        Text,
        nullable=True,
        comment="User agent of the request"
    )

    def __repr__(self):
        return (
            f"<KeyOperationLog id={self.id} "
            f"operation={self.operation_type} "
            f"success={self.success} "
            f"timestamp={self.timestamp}>"
        )

    @classmethod
    def create_log_entry(
        cls,
        operation_type: str,
        success: bool,
        message: str,
        api_key_version_id: Optional[UUID] = None,
        user_id: Optional[UUID] = None,
        details: Optional[dict] = None,
        ip_address: Optional[str] = None,
        user_agent: Optional[str] = None
    ) -> "KeyOperationLog":
        """Create a new log entry"""
        return cls(
            operation_type=operation_type,
            api_key_version_id=api_key_version_id,
            user_id=user_id,
            success=success,
            message=message,
            details=details,
            ip_address=ip_address,
            user_agent=user_agent
        )