"""
Accounts: login, logout, sessions, invitations, password change and reset.

Errors carry a stable code in "detail" (e.g. "invalid_credentials",
"too_short", "link_invalid") that the app translates.

Login, password-reset and link endpoints are rate limited per IP address and
per account (app/core/rate_limit.py). Nothing here logs an email address, an
IP address or a password.
"""

import logging
from typing import Annotated, List, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import mailer, rate_limit
from app.core.database import get_session
from app.core.security import LoginFailed, SecurityService
from app.dependencies import Login, get_login
from app.models.user import User, UserSession
from app.services import accounts
from app.services.accounts import AccountError

logger = logging.getLogger(__name__)
router = APIRouter()

Db = Annotated[AsyncSession, Depends(get_session)]


def get_client_ip(request: Request) -> str:
    """
    The client's IP address, used only as a rate-limit key (hashed, never
    stored). Headers such as X-Forwarded-For are never read here: a client can
    send any value in them. Behind Caddy, uvicorn (--proxy-headers) has
    already put the real address into request.client.
    """
    return request.client.host if request.client else "unknown"


def _fail(error: AccountError) -> HTTPException:
    return HTTPException(status_code=error.status, detail=error.code)


# ------------------------------------------------------------------ schemas

class AccountInfo(BaseModel):
    id: UUID
    email: str
    full_name: str
    organization: Optional[str] = None
    role: str
    must_change_password: bool

    @classmethod
    def of(cls, user: User) -> "AccountInfo":
        return cls(
            id=user.id,
            email=user.email,
            full_name=user.full_name,
            organization=user.organization,
            role=user.role,
            must_change_password=user.must_change_password,
        )


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=1, max_length=200)


class LoginResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int = Field(..., description="Seconds until the login expires")
    user: AccountInfo


class SessionInfo(BaseModel):
    id: UUID
    created_at: str
    last_activity: Optional[str] = None
    expires_at: str
    is_current: bool

    @classmethod
    def of(cls, s: UserSession, current: UUID) -> "SessionInfo":
        return cls(
            id=s.id,
            created_at=s.created_at.isoformat(),
            last_activity=s.last_activity.isoformat() if s.last_activity else None,
            expires_at=s.expires_at.isoformat(),
            is_current=s.id == current,
        )


class PasswordChange(BaseModel):
    current_password: str = Field(..., min_length=1, max_length=200)
    new_password: str = Field(..., min_length=1, max_length=200)


class TokenAndPassword(BaseModel):
    token: str = Field(..., min_length=10, max_length=200)
    password: str = Field(..., min_length=1, max_length=200)


class ResetRequest(BaseModel):
    email: EmailStr


class InvitationInfo(BaseModel):
    email: str
    full_name: str
    expires_at: str


class Message(BaseModel):
    message: str


async def _login_response(db: AsyncSession, user: User) -> LoginResponse:
    result = await SecurityService(db).start_session(user)
    return LoginResponse(
        access_token=result.access_token,
        expires_in=result.expires_in,
        user=AccountInfo.of(result.user),
    )


# -------------------------------------------------------------------- login

@router.post("/login", response_model=LoginResponse)
async def login(body: LoginRequest, request: Request, db: Db):
    """Email and password in, access token out (valid ACCESS_TOKEN_EXPIRE_HOURS)."""
    await rate_limit.enforce(rate_limit.LOGIN_PER_IP, get_client_ip(request))
    await rate_limit.enforce(rate_limit.LOGIN_PER_EMAIL, body.email)
    service = SecurityService(db)
    try:
        result = await service.authenticate(body.email, body.password)
    except LoginFailed as failed:
        if failed.user is not None:
            await accounts.audit(
                db, "account_locked" if failed.locked else "login_failed",
                target_type="user", target_id=failed.user.id,
            )
        logger.info("Login failed" + (" (account locked)" if failed.locked else ""))
        if failed.locked:
            raise HTTPException(status.HTTP_423_LOCKED, detail="account_locked")
        raise HTTPException(
            status.HTTP_401_UNAUTHORIZED,
            detail="invalid_credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )
    await accounts.audit(db, "login", actor=result.user.id, target_type="user", target_id=result.user.id)
    logger.info("Login succeeded")
    return LoginResponse(
        access_token=result.access_token,
        expires_in=result.expires_in,
        user=AccountInfo.of(result.user),
    )


@router.post("/logout", response_model=Message)
async def logout(login: Annotated[Login, Depends(get_login)], db: Db):
    """End this login; its token stops working immediately."""
    await SecurityService(db).end_session(login.session, "logout")
    return Message(message="logged_out")


@router.get("/me", response_model=AccountInfo)
async def me(login: Annotated[Login, Depends(get_login)]):
    return AccountInfo.of(login.user)


# ----------------------------------------------------------------- sessions

@router.get("/sessions", response_model=List[SessionInfo])
async def my_sessions(login: Annotated[Login, Depends(get_login)], db: Db):
    """The devices where this account is logged in."""
    sessions = await SecurityService(db).active_sessions(login.user.id)
    return [SessionInfo.of(s, login.session.id) for s in sessions]


@router.post("/sessions/{session_id}/revoke", response_model=Message)
async def revoke_session(session_id: UUID, login: Annotated[Login, Depends(get_login)], db: Db):
    """Log out one of your own devices."""
    target = await db.get(UserSession, session_id)
    if target is None or target.user_id != login.user.id or not target.is_valid:
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="session_not_found")
    await SecurityService(db).end_session(target, "revoked")
    await accounts.audit(db, "session_revoked", actor=login.user.id, target_type="session", target_id=session_id)
    return Message(message="revoked")


# ---------------------------------------------------------------- passwords

@router.post("/password", response_model=Message)
async def change_password(body: PasswordChange, login: Annotated[Login, Depends(get_login)], db: Db):
    """Change your password. Your other devices are logged out."""
    try:
        await accounts.change_password(
            db, login.user, body.current_password, body.new_password, keep_session=login.session.id
        )
    except AccountError as e:
        raise _fail(e)
    return Message(message="password_changed")


@router.post("/password-reset/request", response_model=Message, status_code=status.HTTP_202_ACCEPTED)
async def request_password_reset(body: ResetRequest, request: Request, db: Db):
    """
    Email a reset link if the address has an active account. The answer is the
    same whether or not it does.
    """
    await rate_limit.enforce(rate_limit.RESET_PER_IP, get_client_ip(request))
    if await rate_limit.hit(rate_limit.RESET_PER_EMAIL, body.email) is None:
        try:
            await accounts.request_password_reset(db, body.email)
        except mailer.EmailError:
            pass  # logged by the mailer; the answer must not differ
    return Message(message="if_account_exists_email_sent")


@router.post("/password-reset/confirm", response_model=LoginResponse)
async def confirm_password_reset(body: TokenAndPassword, request: Request, db: Db):
    """Set a new password with the emailed link, and log in."""
    await rate_limit.enforce(rate_limit.TOKEN_PER_IP, get_client_ip(request))
    try:
        user = await accounts.reset_password(db, body.token, body.password)
    except AccountError as e:
        raise _fail(e)
    return await _login_response(db, user)


# -------------------------------------------------------------- invitations

@router.get("/invitation", response_model=InvitationInfo)
async def invitation(token: str, request: Request, db: Db):
    """Who an invitation link is for, so the app can greet them."""
    await rate_limit.enforce(rate_limit.TOKEN_PER_IP, get_client_ip(request))
    details = await accounts.invitation_details(db, token)
    if details is None:
        raise HTTPException(status.HTTP_410_GONE, detail="link_invalid")
    return InvitationInfo(**details)


@router.post("/invitation/accept", response_model=LoginResponse)
async def accept_invitation(body: TokenAndPassword, request: Request, db: Db):
    """Choose a password with the invitation link, and log in."""
    await rate_limit.enforce(rate_limit.TOKEN_PER_IP, get_client_ip(request))
    try:
        user = await accounts.accept_invitation(db, body.token, body.password)
    except AccountError as e:
        raise _fail(e)
    return await _login_response(db, user)
