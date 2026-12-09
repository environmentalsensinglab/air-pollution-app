"""
Passwords, access tokens and login sessions.

- Passwords: bcrypt (work factor 12). bcrypt reads at most 72 bytes, so longer
  passwords are refused instead of silently cut.
- Access token: a signed JWT that names the user and the login session. It
  carries no role: the role is read from the database on every request, so a
  change of role or a deactivation takes effect at once.
- Session: a row in user_sessions. Logging out, changing the password or an
  administrator's action ends it, and the token stops working immediately.
- Lockout: after MAX_FAILED_LOGIN_ATTEMPTS wrong passwords in a row the account
  is locked for ACCOUNT_LOCKOUT_MINUTES.

Nothing here logs an email address, an IP address or a password.
"""

import logging
import secrets
from dataclasses import dataclass
from datetime import timedelta
from typing import List, Optional, Tuple
from uuid import UUID

import bcrypt
from jose import JWTError, jwt
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.time import now_utc
from app.models.user import NO_PASSWORD, User, UserSession

logger = logging.getLogger(__name__)

ALGORITHM = "HS256"
BCRYPT_ROUNDS = 12
MAX_PASSWORD_BYTES = 72
# last_activity is written at most this often, not on every request.
ACTIVITY_WRITE_INTERVAL = timedelta(minutes=1)


# ------------------------------------------------------------------ passwords

def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt(rounds=BCRYPT_ROUNDS)).decode("utf-8")


def verify_password(password: str, hashed: str) -> bool:
    if not hashed or hashed == NO_PASSWORD:
        return False
    try:
        return bcrypt.checkpw(password.encode("utf-8"), hashed.encode("utf-8"))
    except ValueError:
        return False


_dummy_hash: Optional[str] = None


def burn_password_check(password: str) -> None:
    """Spend the same time as a real check, so an unknown email can't be told
    apart from a wrong password by how long the answer takes."""
    global _dummy_hash
    if _dummy_hash is None:
        _dummy_hash = hash_password(secrets.token_urlsafe(16))
    verify_password(password, _dummy_hash)


def password_problem(password: str, email: str = "") -> Optional[str]:
    """Why [password] can't be used, or None. The codes are translated by the app."""
    if len(password) < settings.password_min_length:
        return "too_short"
    if len(password.encode("utf-8")) > MAX_PASSWORD_BYTES:
        return "too_long"
    if email and password.strip().lower() == email.strip().lower():
        return "same_as_email"
    return None


# --------------------------------------------------------------------- tokens

def create_access_token(user_id: UUID, session: UserSession) -> str:
    claims = {
        "sub": str(user_id),
        "sid": str(session.id),
        "jti": session.jwt_token_id,
        "iat": int(session.created_at.timestamp()),
        "exp": int(session.expires_at.timestamp()),
    }
    return jwt.encode(claims, settings.secret_key, algorithm=ALGORITHM)


def decode_token(token: str) -> Optional[dict]:
    try:
        claims = jwt.decode(token, settings.secret_key, algorithms=[ALGORITHM])
    except JWTError:
        return None
    if not all(k in claims for k in ("sub", "sid", "jti", "exp")):
        return None
    try:
        UUID(claims["sub"]), UUID(claims["sid"])
    except ValueError:
        return None
    return claims


# ------------------------------------------------------------------- sessions

class LoginFailed(Exception):
    """Wrong email or password, or an account that can't log in.
    [locked] is True when the account is (now) locked."""

    def __init__(self, user: Optional[User] = None, locked: bool = False):
        super().__init__("login failed")
        self.user = user
        self.locked = locked


@dataclass
class LoginResult:
    user: User
    session: UserSession
    access_token: str
    expires_in: int


class SecurityService:
    def __init__(self, session: AsyncSession):
        self.db = session

    async def user_by_email(self, email: str) -> Optional[User]:
        result = await self.db.execute(select(User).where(User.email == email.strip().lower()))
        return result.scalar_one_or_none()

    async def authenticate(self, email: str, password: str) -> LoginResult:
        """Check the password and start a session. Raises LoginFailed."""
        user = await self.user_by_email(email)
        if user is None or not user.can_log_in:
            burn_password_check(password)
            raise LoginFailed(user)
        if user.is_locked:
            burn_password_check(password)
            raise LoginFailed(user, locked=True)

        if not verify_password(password, user.hashed_password):
            user.failed_login_attempts += 1
            locked = user.failed_login_attempts >= settings.max_failed_login_attempts
            if locked:
                user.locked_until = now_utc() + timedelta(minutes=settings.account_lockout_minutes)
                user.failed_login_attempts = 0
            await self.db.commit()
            raise LoginFailed(user, locked=locked)

        user.failed_login_attempts = 0
        user.locked_until = None
        user.last_login = now_utc()
        return await self.start_session(user)

    async def start_session(self, user: User) -> LoginResult:
        started = now_utc()
        session = UserSession(
            user_id=user.id,
            jwt_token_id=secrets.token_urlsafe(16)[:36],
            created_at=started,
            expires_at=started + timedelta(hours=settings.access_token_expire_hours),
            last_activity=started,
            is_active=True,
        )
        self.db.add(session)
        await self.db.commit()
        await self.db.refresh(session)
        return LoginResult(
            user=user,
            session=session,
            access_token=create_access_token(user.id, session),
            expires_in=int((session.expires_at - started).total_seconds()),
        )

    async def resolve_token(self, token: str) -> Optional[Tuple[User, UserSession]]:
        """The user and session behind a token, or None if it may not be used."""
        claims = decode_token(token)
        if claims is None:
            return None
        session = await self.db.get(UserSession, UUID(claims["sid"]))
        if (
            session is None
            or not session.is_valid
            or str(session.user_id) != claims["sub"]
            or session.jwt_token_id != claims["jti"]
        ):
            return None
        user = await self.db.get(User, session.user_id)
        if user is None or not user.can_log_in or user.is_locked:
            return None
        now = now_utc()
        if session.last_activity is None or now - session.last_activity > ACTIVITY_WRITE_INTERVAL:
            session.last_activity = now
            await self.db.commit()
        return user, session

    async def end_session(self, session: UserSession, reason: str) -> None:
        if session.is_active:
            session.is_active = False
            session.invalidated_at = now_utc()
            session.invalidation_reason = reason
            await self.db.commit()

    async def end_sessions(self, user_id: UUID, reason: str, keep: Optional[UUID] = None) -> int:
        """End every active session of a user, except [keep]. Returns how many."""
        stmt = (
            update(UserSession)
            .where(UserSession.user_id == user_id, UserSession.is_active.is_(True))
            .values(is_active=False, invalidated_at=now_utc(), invalidation_reason=reason)
        )
        if keep is not None:
            stmt = stmt.where(UserSession.id != keep)
        result = await self.db.execute(stmt)
        await self.db.commit()
        return result.rowcount or 0

    async def active_sessions(self, user_id: UUID) -> List[UserSession]:
        now = now_utc()
        result = await self.db.execute(
            select(UserSession)
            .where(
                UserSession.user_id == user_id,
                UserSession.is_active.is_(True),
                UserSession.expires_at > now,
            )
            .order_by(UserSession.created_at.desc())
        )
        return list(result.scalars().all())
