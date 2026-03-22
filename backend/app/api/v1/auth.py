"""
Authentication API Endpoints

Provides user authentication endpoints for the air quality monitoring system.
Implements JWT token-based authentication with session management.

ENDPOINTS:
- POST /auth/login: Authenticate with email/password, get JWT token
- POST /auth/logout: Invalidate current session/token
- GET /auth/me: Get current user information
- GET /auth/sessions: Get active sessions for current user

USER MODEL:
Designed for single researcher account that multiple people can access.
Supports session management for tracking concurrent logins.

SECURITY FEATURES:
- Account lockout protection
- Session tracking and management
- Secure JWT token handling
- IP address and user agent logging
"""

import logging
from typing import List, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, status, Body
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel, EmailStr, Field

from app.core.database import get_session
from app.core.security import SecurityService
from app.models.user import User, UserSession

logger = logging.getLogger(__name__)

router = APIRouter()
security = HTTPBearer()


# === SCHEMAS ===

class LoginRequest(BaseModel):
    """Login request schema"""
    email: EmailStr = Field(..., example="researcher@university.edu")
    password: str = Field(..., min_length=8, example="secure_password_123")


class LoginResponse(BaseModel):
    """Login response schema"""
    access_token: str
    token_type: str = "bearer"
    expires_in: int = Field(..., description="Token expiration in seconds")
    user_info: dict = Field(..., description="Basic user information")


class UserInfo(BaseModel):
    """User information schema"""
    id: UUID
    email: str
    full_name: str
    role: str
    organization: Optional[str] = None
    last_login: Optional[str] = None
    is_active: bool

    @classmethod
    def from_user(cls, user: User):
        return cls(
            id=user.id,
            email=user.email,
            full_name=user.full_name,
            role=user.role,
            organization=user.organization,
            last_login=user.last_login.isoformat() if user.last_login else None,
            is_active=user.is_active,
        )

    class Config:
        from_attributes = True


class SessionInfo(BaseModel):
    """Session information schema"""
    id: UUID
    created_at: str
    last_activity: Optional[str] = None
    ip_address: str
    user_agent: Optional[str] = None
    expires_at: str
    is_current: bool

    @classmethod
    def from_session(cls, session: UserSession, current_session_id: UUID):
        return cls(
            id=session.id,
            created_at=session.created_at.isoformat(),
            last_activity=session.last_activity.isoformat() if session.last_activity else None,
            ip_address=session.ip_address,
            user_agent=session.user_agent,
            expires_at=session.expires_at.isoformat(),
            is_current=session.id == current_session_id,
        )


class LogoutResponse(BaseModel):
    """Logout response schema"""
    message: str = "Successfully logged out"


# === AUTHENTICATION DEPENDENCY ===

async def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    session: AsyncSession = Depends(get_session)
) -> User:
    """
    FastAPI dependency to get current authenticated user from JWT token.

    Args:
        credentials: Bearer token from Authorization header
        session: Database session

    Returns:
        Current authenticated user

    Raises:
        HTTPException: If token is invalid or user not authorized
    """
    security_service = SecurityService(session)

    user = await security_service.get_current_user(credentials.credentials)

    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return user


async def get_current_researcher(
    current_user: User = Depends(get_current_user)
) -> User:
    """
    FastAPI dependency that requires researcher role.

    Args:
        current_user: Current authenticated user

    Returns:
        Current user (if they have researcher role)

    Raises:
        HTTPException: If user doesn't have researcher role
    """
    if not current_user.is_researcher:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Researcher access required"
        )

    return current_user


def get_client_ip(request: Request) -> str:
    """Extract client IP address from request"""
    # Check for forwarded IP (behind proxy)
    forwarded_for = request.headers.get("x-forwarded-for")
    if forwarded_for:
        return forwarded_for.split(",")[0].strip()

    # Check for real IP header
    real_ip = request.headers.get("x-real-ip")
    if real_ip:
        return real_ip

    # Fallback to direct connection IP
    return request.client.host if request.client else "unknown"


# === ENDPOINTS ===

@router.post("/login", response_model=LoginResponse, status_code=200)
async def login(
    login_data: LoginRequest,
    request: Request,
    session: AsyncSession = Depends(get_session)
):
    """
    Authenticate user and return JWT access token.

    **Process:**
    1. Validate email and password
    2. Check account status (active, not locked)
    3. Create new user session
    4. Generate JWT access token
    5. Return token and user info

    **Security Features:**
    - Account lockout after 5 failed attempts (30 minutes)
    - Session tracking with IP and user agent
    - Secure password verification with BCrypt

    **Response:**
    Returns access token, expiration time, and basic user information.
    """
    security_service = SecurityService(session)

    # Extract client information
    client_ip = get_client_ip(request)
    user_agent = request.headers.get("user-agent")

    # Authenticate user
    auth_result = await security_service.authenticate_user(
        email=login_data.email,
        password=login_data.password,
        ip_address=client_ip,
        user_agent=user_agent
    )

    if not auth_result:
        logger.warning(f"Failed login attempt for {login_data.email} from {client_ip}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
            headers={"WWW-Authenticate": "Bearer"},
        )

    logger.info(f"Successful login for {login_data.email} from {client_ip}")

    # Return login response
    return LoginResponse(
        access_token=auth_result["access_token"],
        token_type=auth_result["token_type"],
        expires_in=auth_result["expires_in"],
        user_info=UserInfo.from_user(auth_result["user"]).dict()
    )


@router.post("/logout", response_model=LogoutResponse, status_code=200)
async def logout(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    session: AsyncSession = Depends(get_session)
):
    """
    Logout current user by invalidating their session.

    **Process:**
    1. Decode JWT token to get session ID
    2. Mark session as inactive in database
    3. Token becomes immediately invalid

    **Security:**
    Session invalidation prevents token reuse even if JWT hasn't expired.
    """
    security_service = SecurityService(session)

    # Decode token to get session ID
    payload = security_service.decode_token(credentials.credentials)
    if not payload:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid token"
        )

    session_id = payload.get("sid")
    if not session_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid token format"
        )

    # Invalidate session
    success = await security_service.logout_user(UUID(session_id))

    if not success:
        logger.warning(f"Logout attempt with invalid session: {session_id}")
        # Don't fail - token might already be expired
        pass

    logger.info(f"User logged out, session {session_id} invalidated")

    return LogoutResponse()


@router.get("/me", response_model=UserInfo, status_code=200)
async def get_current_user_info(
    current_user: User = Depends(get_current_user)
):
    """
    Get current authenticated user's information.

    **Response:**
    Returns user profile data including role, organization, and last login.
    Used by frontend to display user info and determine permissions.
    """
    return UserInfo.from_user(current_user)


@router.get("/sessions", response_model=List[SessionInfo], status_code=200)
async def get_user_sessions(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Get active sessions for current user (researcher only).

    **Purpose:**
    Security monitoring - allows researchers to see all active logins
    and detect unauthorized access.

    **Response:**
    List of active sessions with creation time, IP address, user agent,
    and indication of current session.
    """
    security_service = SecurityService(session)

    # Get current session ID from token
    payload = security_service.decode_token(credentials.credentials)
    current_session_id = UUID(payload["sid"]) if payload else None

    # Get all active sessions for user
    active_sessions = await security_service.get_user_sessions(current_user.id)

    # Convert to response format
    session_list = [
        SessionInfo.from_session(user_session, current_session_id)
        for user_session in active_sessions
    ]

    return session_list


@router.post("/sessions/{session_id}/invalidate", status_code=200)
async def invalidate_session(
    session_id: UUID,
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Invalidate a specific session (researcher only).

    **Purpose:**
    Allow researchers to remotely log out suspicious sessions
    or clean up old sessions from shared computers.

    **Security:**
    Researchers can only invalidate their own sessions.
    """
    security_service = SecurityService(session)

    # Verify session belongs to current user
    user_sessions = await security_service.get_user_sessions(current_user.id)
    session_ids = {s.id for s in user_sessions}

    if session_id not in session_ids:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Session not found or access denied"
        )

    # Invalidate session
    success = await security_service.logout_user(session_id)

    if not success:
        raise HTTPException(
            status_code=status.HTTP_410_GONE,
            detail="Session already invalid"
        )

    logger.info(f"Session {session_id} invalidated by user {current_user.id}")

    return {"message": f"Session {session_id} invalidated successfully"}


# === HEALTH CHECK ===

@router.get("/health", status_code=200)
async def auth_health_check():
    """
    Authentication service health check.

    **Purpose:**
    Verify authentication system is operational.
    Used by monitoring systems and load balancers.
    """
    return {
        "status": "healthy",
        "service": "authentication",
        "features": {
            "jwt_auth": True,
            "session_management": True,
            "account_lockout": True,
            "role_based_access": True,
        }
    }