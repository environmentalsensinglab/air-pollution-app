"""
Settings an administrator changes in the app, stored in app_settings.
Each falls back to its environment value until it is set.
"""

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.purpleair_config import DATA_RETENTION_DAYS, POLLING_INTERVAL_SECONDS
from app.models.polling import AppSetting

POLLING_INTERVAL = "polling_interval_seconds"
RETENTION_DAYS = "data_retention_days"

# name: (default, minimum, maximum)
LIMITS = {
    POLLING_INTERVAL: (int(POLLING_INTERVAL_SECONDS), 60, 3600),
    RETENTION_DAYS: (DATA_RETENTION_DAYS, 30, 3650),
}


async def get_int(db: AsyncSession, name: str) -> int:
    default, low, high = LIMITS[name]
    raw = (await db.execute(select(AppSetting.value).where(AppSetting.key == name))).scalar_one_or_none()
    try:
        return min(high, max(low, int(raw)))
    except (TypeError, ValueError):
        return default


async def set_int(db: AsyncSession, name: str, value: int) -> None:
    """Store [value] (already checked against LIMITS); the caller commits."""
    stmt = pg_insert(AppSetting).values(key=name, value=str(value))
    await db.execute(stmt.on_conflict_do_update(index_elements=["key"], set_={"value": str(value)}))
