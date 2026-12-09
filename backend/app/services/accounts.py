"""
Account flows: invitations, password reset, password change, and the audit log.

One-time links: the secret is a random 32-byte token that exists only in the
email; the database keeps an HMAC of it. A new invitation or reset replaces
any unused one of the same kind for that user. A link works once.
"""

import hashlib
import hmac
import logging
import secrets
from datetime import timedelta
from typing import Optional
from urllib.parse import urlencode
from uuid import UUID

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import mailer
from app.core.config import settings
from app.core.security import SecurityService, hash_password, password_problem, verify_password
from app.core.time import now_utc
from app.models.user import NO_PASSWORD, ROLES, AuditLog, OneTimeCode, User

logger = logging.getLogger(__name__)


class AccountError(Exception):
    """A request that can't be done; [code] is a stable, translatable reason."""

    def __init__(self, code: str, status: int = 400):
        super().__init__(code)
        self.code = code
        self.status = status


def normalize_email(email: str) -> str:
    return email.strip().lower()


# ------------------------------------------------------------------ audit log

async def audit(
    db: AsyncSession,
    action: str,
    actor: Optional[UUID] = None,
    target_type: Optional[str] = None,
    target_id: Optional[object] = None,
    details: Optional[dict] = None,
    commit: bool = True,
) -> None:
    """Record an action. Never pass secrets, passwords or IP addresses."""
    db.add(AuditLog(
        created_at=now_utc(),
        actor_user_id=actor,
        action=action,
        target_type=target_type,
        target_id=str(target_id) if target_id is not None else None,
        details=details,
    ))
    if commit:
        await db.commit()


# ----------------------------------------------------------- one-time codes

def _code_hash(secret: str) -> str:
    return hmac.new(settings.secret_key.encode(), secret.encode(), hashlib.sha256).hexdigest()


async def _new_code(db: AsyncSession, user: User, purpose: str, lifetime: timedelta) -> str:
    """Create a code (replacing unused ones of the same purpose); returns the secret."""
    now = now_utc()
    await db.execute(
        update(OneTimeCode)
        .where(OneTimeCode.user_id == user.id, OneTimeCode.purpose == purpose, OneTimeCode.used_at.is_(None))
        .values(used_at=now)
    )
    secret = secrets.token_urlsafe(32)
    db.add(OneTimeCode(
        user_id=user.id,
        purpose=purpose,
        code_hash=_code_hash(secret),
        created_at=now,
        expires_at=now + lifetime,
    ))
    return secret


async def _usable_code(db: AsyncSession, secret: str, purpose: str) -> Optional[OneTimeCode]:
    if not secret or len(secret) > 200:
        return None
    result = await db.execute(
        select(OneTimeCode).where(OneTimeCode.code_hash == _code_hash(secret), OneTimeCode.purpose == purpose)
    )
    code = result.scalar_one_or_none()
    return code if code is not None and code.is_usable else None


def _link(path: str, secret: str) -> str:
    return f"{settings.public_app_url.rstrip('/')}/{path}?{urlencode({'token': secret})}"


# --------------------------------------------------------------- invitations

async def invite(
    db: AsyncSession,
    admin: User,
    email: str,
    full_name: str,
    role: str = "researcher",
    organization: Optional[str] = None,
) -> User:
    """
    Invite someone: create the account (without a password) and email a link
    to choose one. Inviting an address again while the invitation is still
    pending sends a fresh link; an existing active account is refused.
    """
    if role not in ROLES:
        raise AccountError("bad_role")
    email = normalize_email(email)
    full_name = full_name.strip()
    if not full_name:
        raise AccountError("name_required")

    result = await db.execute(select(User).where(User.email == email))
    user = result.scalar_one_or_none()
    if user is not None and user.status != "invited":
        raise AccountError("account_exists", status=409)
    if user is None:
        user = User(
            email=email,
            hashed_password=NO_PASSWORD,
            full_name=full_name,
            organization=(organization or "").strip() or None,
            role=role,
            is_active=True,
            created_at=now_utc(),
            failed_login_attempts=0,
        )
        db.add(user)
        await db.flush()
    else:
        user.full_name = full_name
        user.organization = (organization or "").strip() or None
        user.role = role

    secret = await _new_code(db, user, "invite", timedelta(hours=settings.invite_expire_hours))
    await audit(db, "user_invited", actor=admin.id, target_type="user", target_id=user.id,
                details={"role": role}, commit=False)
    await db.commit()

    subject, body = mailer.invitation(
        full_name, _link("invite", secret), settings.invite_expire_hours, admin.full_name
    )
    await mailer.send(email, subject, body)
    return user


async def invitation_details(db: AsyncSession, secret: str) -> Optional[dict]:
    """What the accept-invitation screen shows, or None if the link can't be used."""
    code = await _usable_code(db, secret, "invite")
    if code is None:
        return None
    user = await db.get(User, code.user_id)
    if user is None or user.status != "invited":
        return None
    return {"email": user.email, "full_name": user.full_name, "expires_at": code.expires_at.isoformat()}


async def accept_invitation(db: AsyncSession, secret: str, password: str) -> User:
    code = await _usable_code(db, secret, "invite")
    user = await db.get(User, code.user_id) if code else None
    if code is None or user is None or user.status != "invited":
        raise AccountError("link_invalid", status=410)
    problem = password_problem(password, user.email)
    if problem:
        raise AccountError(problem)
    now = now_utc()
    user.hashed_password = hash_password(password)
    user.password_changed_at = now
    user.must_change_password = False
    code.used_at = now
    await audit(db, "invitation_accepted", actor=user.id, target_type="user", target_id=user.id, commit=False)
    await db.commit()
    return user


# ------------------------------------------------------------ password reset

async def request_password_reset(db: AsyncSession, email: str) -> None:
    """
    Email a reset link if [email] belongs to an active account. The caller
    answers the same way either way, so this can't be used to find out which
    addresses have accounts.
    """
    result = await db.execute(select(User).where(User.email == normalize_email(email)))
    user = result.scalar_one_or_none()
    if user is None or user.status != "active":
        return
    minutes = settings.password_reset_expire_minutes
    secret = await _new_code(db, user, "password_reset", timedelta(minutes=minutes))
    await audit(db, "password_reset_requested", actor=user.id, target_type="user", target_id=user.id, commit=False)
    await db.commit()
    subject, body = mailer.password_reset(user.full_name, _link("reset-password", secret), minutes)
    await mailer.send(user.email, subject, body)


async def reset_password(db: AsyncSession, secret: str, password: str) -> User:
    code = await _usable_code(db, secret, "password_reset")
    user = await db.get(User, code.user_id) if code else None
    if code is None or user is None or user.status != "active":
        raise AccountError("link_invalid", status=410)
    problem = password_problem(password, user.email)
    if problem:
        raise AccountError(problem)
    now = now_utc()
    user.hashed_password = hash_password(password)
    user.password_changed_at = now
    user.must_change_password = False
    user.failed_login_attempts = 0
    user.locked_until = None
    code.used_at = now
    await audit(db, "password_reset", actor=user.id, target_type="user", target_id=user.id, commit=False)
    await db.commit()
    # Whoever knew the old password is logged out everywhere.
    await SecurityService(db).end_sessions(user.id, "password_reset")
    return user


# ----------------------------------------------------------- password change

async def change_password(
    db: AsyncSession, user: User, current_password: str, new_password: str, keep_session: UUID
) -> None:
    if not verify_password(current_password, user.hashed_password):
        raise AccountError("wrong_password")
    if current_password == new_password:
        raise AccountError("same_password")
    problem = password_problem(new_password, user.email)
    if problem:
        raise AccountError(problem)
    user.hashed_password = hash_password(new_password)
    user.password_changed_at = now_utc()
    user.must_change_password = False
    await audit(db, "password_changed", actor=user.id, target_type="user", target_id=user.id, commit=False)
    await db.commit()
    # Other devices are logged out; this one stays logged in.
    await SecurityService(db).end_sessions(user.id, "password_changed", keep=keep_session)
