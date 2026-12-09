"""
Daily purge of account data that is no longer needed (privacy policy):
- login sessions 30 days after they ended or expired,
- one-time links (invitation, reset) 7 days after they were used or expired,
- audit log entries older than AUDIT_RETENTION_DAYS (default 365).
"""

from datetime import timedelta

from sqlalchemy import delete, or_
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.time import now_utc
from app.models.user import AuditLog, OneTimeCode, UserSession

SESSION_KEEP = timedelta(days=30)
CODE_KEEP = timedelta(days=7)


async def purge_account_data(db: AsyncSession) -> dict:
    now = now_utc()
    sessions = await db.execute(delete(UserSession).where(or_(
        UserSession.expires_at < now - SESSION_KEEP,
        UserSession.invalidated_at < now - SESSION_KEEP,
    )))
    codes = await db.execute(delete(OneTimeCode).where(or_(
        OneTimeCode.expires_at < now - CODE_KEEP,
        OneTimeCode.used_at < now - CODE_KEEP,
    )))
    audit = await db.execute(delete(AuditLog).where(
        AuditLog.created_at < now - timedelta(days=settings.audit_retention_days)
    ))
    await db.commit()
    return {
        "sessions": sessions.rowcount or 0,
        "one_time_codes": codes.rowcount or 0,
        "audit_entries": audit.rowcount or 0,
    }
