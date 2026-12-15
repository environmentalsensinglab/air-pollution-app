"""The public sensor list (map, list and graphs), kept ready-encoded in Redis.

The poller rebuilds it right after storing new readings, and admin changes that
affect it (hiding or renaming a sensor, adding or changing an area) drop it, so
visitors almost always get the stored copy without touching the database.
"""

import logging

from app.core.cache import cache, CacheKeys
from app.core.http_cache import encode
from app.repositories.sensor import SensorRepository

logger = logging.getLogger(__name__)

# The poller's copy outlives a missed poll; it is replaced every poll.
POLLER_TTL_SECONDS = 15 * 60
# A copy built for a visitor lives briefly: had it been read just before a
# poll committed, it would otherwise hide that poll's values for long.
VISITOR_TTL_SECONDS = 60


async def build(repo: SensorRepository) -> str:
    return encode(await repo.get_all_with_latest_readings())


async def body(repo: SensorRepository) -> str:
    """The stored copy, or a fresh one (stored for the next visitor)."""
    stored = await cache.get(CacheKeys.SENSORS_LIST)
    if isinstance(stored, str):
        return stored
    text = await build(repo)
    await cache.set(CacheKeys.SENSORS_LIST, text, VISITOR_TTL_SECONDS)
    return text


async def refresh(session) -> None:
    """Rebuild and store the copy (after a poll). Never raises."""
    try:
        text = await build(SensorRepository(session))
        await cache.set(CacheKeys.SENSORS_LIST, text, POLLER_TTL_SECONDS)
    except Exception as e:
        logger.warning(f"Could not refresh the cached sensor list (non-fatal): {e}")
        await invalidate()


async def invalidate() -> None:
    """Drop the copy so the next request rebuilds it. Never raises."""
    try:
        await cache.delete(CacheKeys.SENSORS_LIST)
    except Exception as e:
        logger.warning(f"Cache invalidation failed (non-fatal): {e}")
