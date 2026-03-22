"""
Security Service - Authentication, Password Hashing, and JWT Management

Handles all security-related operations for the air quality monitoring system.
Implements JWT token authentication with BCrypt password hashing.

KEY FEATURES:
- BCrypt password hashing with salt rounds
- JWT token generation and validation
- Session management with token blacklisting
- Account lockout protection against brute force
- Role-based access control helpers

USER SPECIFICATIONS:
- JWT tokens for authentication
- Single researcher account model
- Simple authentication without complex session management

SECURITY STANDARDS:
- OWASP-compliant password hashing (BCrypt)
- JWT with secure random secrets
- Account lockout after failed attempts
- Secure token expiration handling
"""

import secrets
import logging
from datetime import datetime, timedelta
from typing import Optional, Dict, Any, List
from uuid import UUID

import bcrypt
from jose import JWTError, jwt
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.models.user import User, UserSession

logger = logging.getLogger(__name__)


class SecurityService:
    """
    Core security service for authentication and authorization.

    Provides a clean interface for password hashing, JWT tokens,
    and user session management.
    """

    # Security configuration
    ALGORITHM = "HS256"
    ACCESS_TOKEN_EXPIRE_HOURS = 24
    PASSWORD_SALT_ROUNDS = 12  # BCrypt work factor (increases with computing power)
    MAX_FAILED_ATTEMPTS = 5
    LOCKOUT_DURATION_MINUTES = 30

    def __init__(self, session: AsyncSession):
        self.session = session

    # === PASSWORD MANAGEMENT ===

    @staticmethod
    def hash_password(password: str) -> str:
        """
        Hash password using BCrypt with salt.

        Args:
            password: Plain text password

        Returns:
            BCrypt hash string (safe to store in database)

        Security Notes:
        - Uses 12 salt rounds (secure as of 2024)
        - BCrypt automatically generates unique salt
        - Result includes salt + hash (no separate storage needed)
        """
        password_bytes = password.encode('utf-8')
        salt = bcrypt.gensalt(rounds=SecurityService.PASSWORD_SALT_ROUNDS)
        hashed = bcrypt.hashpw(password_bytes, salt)
        return hashed.decode('utf-8')

    @staticmethod
    def verify_password(password: str, hashed_password: str) -> bool:
        """
        Verify password against stored hash.

        Args:
            password: Plain text password to verify
            hashed_password: BCrypt hash from database

        Returns:
            True if password matches, False otherwise

        Security Notes:
        - Constant-time comparison prevents timing attacks
        - BCrypt handles salt extraction automatically
        """
        try:
            password_bytes = password.encode('utf-8')
            hashed_bytes = hashed_password.encode('utf-8')
            return bcrypt.checkpw(password_bytes, hashed_bytes)
        except (ValueError, TypeError) as e:
            logger.warning(f"Password verification failed: {e}")
            return False

    # === JWT TOKEN MANAGEMENT ===

    @classmethod
    def create_access_token(
        cls,
        user_id: UUID,
        session_id: UUID,
        expires_delta: Optional[timedelta] = None
    ) -> str:
        """
        Create JWT access token for authenticated user.

        Args:
            user_id: UUID of the authenticated user
            session_id: UUID of the user session (for token blacklisting)
            expires_delta: Custom token expiration (optional)

        Returns:
            JWT token string

        Token Claims:
        - sub: User ID (subject)
        - sid: Session ID (for blacklisting)
        - jti: JWT ID (unique token identifier)
        - exp: Expiration timestamp
        - iat: Issued at timestamp
        - role: User role for authorization
        """
        if expires_delta:
            expire = datetime.utcnow() + expires_delta
        else:
            expire = datetime.utcnow() + timedelta(hours=cls.ACCESS_TOKEN_EXPIRE_HOURS)

        # Create JWT payload
        to_encode = {
            "sub": str(user_id),  # Subject (user ID)
            "sid": str(session_id),  # Session ID
            "jti": secrets.token_urlsafe(16),  # JWT ID (for blacklisting)
            "exp": expire,  # Expiration time
            "iat": datetime.utcnow(),  # Issued at
            "role": "researcher",  # Role (can be dynamic later)
        }

        # Sign JWT with secret key
        encoded_jwt = jwt.encode(
            to_encode,
            settings.SECRET_KEY,
            algorithm=cls.ALGORITHM
        )

        return encoded_jwt

    @classmethod
    def decode_token(cls, token: str) -> Optional[Dict[str, Any]]:
        """
        Decode and validate JWT token.

        Args:
            token: JWT token string

        Returns:
            Token payload if valid, None if invalid

        Validation:
        - Signature verification
        - Expiration check
        - Required claims presence
        """
        try:
            payload = jwt.decode(
                token,
                settings.SECRET_KEY,
                algorithms=[cls.ALGORITHM]
            )

            # Verify required claims exist
            required_claims = ["sub", "sid", "jti", "exp", "role"]
            if not all(claim in payload for claim in required_claims):
                logger.warning("JWT missing required claims")
                return None

            return payload

        except JWTError as e:
            logger.warning(f"JWT validation failed: {e}")
            return None

    async def get_current_user(self, token: str) -> Optional[User]:
        """
        Get current user from JWT token.

        Args:
            token: JWT access token

        Returns:
            User object if token is valid and session is active, None otherwise

        Validation Steps:
        1. Decode JWT token
        2. Verify session is still active
        3. Load user from database
        4. Check user account status
        """
        # Decode token
        payload = self.decode_token(token)
        if not payload:
            return None

        # Extract user and session IDs
        user_id = payload.get("sub")
        session_id = payload.get("sid")

        if not user_id or not session_id:
            return None

        try:
            # Check if session is still valid
            session_stmt = select(UserSession).where(
                UserSession.id == UUID(session_id)
            ).where(
                UserSession.is_active == True
            )

            session_result = await self.session.execute(session_stmt)
            user_session = session_result.scalar_one_or_none()

            if not user_session or user_session.is_expired:
                logger.info(f"Session {session_id} is invalid or expired")
                return None

            # Load user
            user_stmt = select(User).where(User.id == UUID(user_id))
            user_result = await self.session.execute(user_stmt)
            user = user_result.scalar_one_or_none()

            if not user or not user.is_active or user.is_locked:
                logger.info(f"User {user_id} is inactive or locked")
                return None

            # Update session last activity
            user_session.last_activity = datetime.utcnow()
            await self.session.commit()

            return user

        except (ValueError, Exception) as e:
            logger.error(f"Error validating user session: {e}")
            return None

    # === AUTHENTICATION ===

    async def authenticate_user(
        self,
        email: str,
        password: str,
        ip_address: str,
        user_agent: Optional[str] = None
    ) -> Optional[Dict[str, Any]]:
        """
        Authenticate user with email and password.

        Args:
            email: User email address
            password: Plain text password
            ip_address: Client IP address
            user_agent: Client user agent string (optional)

        Returns:
            Authentication result dictionary with user and tokens, or None if failed

        Security Features:
        - Account lockout after failed attempts
        - Failed attempt tracking
        - Session creation and tracking
        """
        # Find user by email
        user_stmt = select(User).where(User.email == email)
        result = await self.session.execute(user_stmt)
        user = result.scalar_one_or_none()

        if not user:
            # Log failed attempt (email not found)
            logger.warning(f"Login attempt with unknown email: {email} from {ip_address}")
            return None

        # Check if account is locked
        if user.is_locked:
            logger.warning(f"Login attempt on locked account: {email} from {ip_address}")
            return None

        # Check if account is active
        if not user.is_active:
            logger.warning(f"Login attempt on inactive account: {email} from {ip_address}")
            return None

        # Verify password
        if not self.verify_password(password, user.hashed_password):
            # Increment failed attempts
            user.failed_login_attempts += 1

            # Lock account if too many failures
            if user.failed_login_attempts >= self.MAX_FAILED_ATTEMPTS:
                user.locked_until = datetime.utcnow() + timedelta(
                    minutes=self.LOCKOUT_DURATION_MINUTES
                )
                logger.warning(f"Account locked due to failed attempts: {email}")

            await self.session.commit()
            logger.warning(f"Failed login attempt for {email} from {ip_address}")
            return None

        # Successful authentication - reset failed attempts
        user.failed_login_attempts = 0
        user.locked_until = None
        user.last_login = datetime.utcnow()
        user.last_login_ip = ip_address

        # Create new session
        session = UserSession(
            user_id=user.id,
            jwt_token_id=secrets.token_urlsafe(16),
            ip_address=ip_address,
            user_agent=user_agent,
            expires_at=datetime.utcnow() + timedelta(hours=self.ACCESS_TOKEN_EXPIRE_HOURS)
        )

        self.session.add(session)
        await self.session.commit()
        await self.session.refresh(session)

        # Generate access token
        access_token = self.create_access_token(
            user_id=user.id,
            session_id=session.id
        )

        logger.info(f"Successful login for {email} from {ip_address}")

        return {
            "access_token": access_token,
            "token_type": "bearer",
            "expires_in": self.ACCESS_TOKEN_EXPIRE_HOURS * 3600,  # seconds
            "user": user,
            "session_id": session.id,
        }

    async def logout_user(self, session_id: UUID) -> bool:
        """
        Logout user by invalidating their session.

        Args:
            session_id: UUID of the session to invalidate

        Returns:
            True if session was found and invalidated, False otherwise
        """
        stmt = select(UserSession).where(UserSession.id == session_id)
        result = await self.session.execute(stmt)
        session = result.scalar_one_or_none()

        if not session:
            return False

        # Invalidate session
        session.is_active = False
        session.invalidated_at = datetime.utcnow()
        session.invalidation_reason = "logout"

        await self.session.commit()
        logger.info(f"Session {session_id} invalidated via logout")
        return True

    # === SESSION MANAGEMENT ===

    async def cleanup_expired_sessions(self) -> int:
        """
        Clean up expired sessions from database.

        Returns:
            Number of sessions cleaned up
        """
        cutoff_time = datetime.utcnow()

        # Find expired sessions
        stmt = select(UserSession).where(
            UserSession.expires_at < cutoff_time
        ).where(
            UserSession.is_active == True
        )

        result = await self.session.execute(stmt)
        expired_sessions = result.scalars().all()

        # Mark as expired
        for session in expired_sessions:
            session.is_active = False
            session.invalidated_at = datetime.utcnow()
            session.invalidation_reason = "expired"

        if expired_sessions:
            await self.session.commit()
            logger.info(f"Cleaned up {len(expired_sessions)} expired sessions")

        return len(expired_sessions)

    async def get_user_sessions(self, user_id: UUID) -> List[UserSession]:
        """
        Get active sessions for a user (for security monitoring).

        Args:
            user_id: UUID of the user

        Returns:
            List of active sessions for the user
        """
        stmt = (
            select(UserSession)
            .where(UserSession.user_id == user_id)
            .where(UserSession.is_active == True)
            .order_by(UserSession.last_activity.desc())
        )

        result = await self.session.execute(stmt)
        return result.scalars().all()

    # === AUTHORIZATION HELPERS ===

    @staticmethod
    def require_role(required_role: str):
        """
        Decorator for endpoints that require specific role.

        Args:
            required_role: Role required to access endpoint

        Returns:
            Decorator function
        """
        def decorator(func):
            func._required_role = required_role
            return func
        return decorator

    @staticmethod
    def require_researcher(func):
        """Decorator for researcher-only endpoints"""
        return SecurityService.require_role("researcher")(func)