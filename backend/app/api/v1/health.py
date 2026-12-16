"""
Health and Status Endpoints

This module provides health check and system status endpoints for:
- Basic health check (for load balancers)
- Detailed status (for monitoring/debugging)
- Cache status (for user notification about degraded service)

USAGE:
    GET /health         → Basic health check (always returns 200 if API is up)
    GET /api/v1/health/data → 503 when data collection has stopped (for the
                          uptime monitor and the deploy check)
    GET /api/v1/status  → Detailed status including cache, database, etc.

GRACEFUL DEGRADATION:
    When cache (Redis) is unavailable, the status endpoint tells users:
    - What features are still available (database queries, AQI, etc.)
    - What features are degraded (slower map loading)
    - User-friendly message explaining the situation
"""

import logging
from datetime import datetime, timedelta
from typing import Optional
from fastapi import APIRouter, Depends
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import func, select, text

from app.core.database import get_session
from app.core.time import now_utc
from app.core.cache import cache, CacheHealth
from app.models.polling import PollingBox, SystemHeartbeat
from app.services import app_settings


router = APIRouter()
logger = logging.getLogger(__name__)

# These pages are public: they say *that* a component failed, never the raw
# error (which can contain host names, ports or driver details). The details
# go to the server log.
GENERIC_ERROR = "unavailable"


def _public_error(error: Optional[str]) -> Optional[str]:
    return GENERIC_ERROR if error else None


# =============================================================================
# RESPONSE SCHEMAS
# =============================================================================

class HealthResponse(BaseModel):
    """Basic health check response."""
    status: str = Field(..., example="ok")
    timestamp: datetime = Field(default_factory=now_utc)


class CacheStatusResponse(BaseModel):
    """Cache status for user notification."""
    health: str = Field(..., example="healthy")
    is_available: bool = Field(..., example=True)
    last_successful_connection: Optional[str] = Field(None)
    last_error: Optional[str] = Field(None)
    available_without_cache: list[str] = Field(...)
    unavailable_without_cache: list[str] = Field(...)
    message: str = Field(..., example="All systems operational")


class DatabaseStatusResponse(BaseModel):
    """Database status."""
    is_connected: bool = Field(..., example=True)
    pool_size: int = Field(..., example=10)
    last_error: Optional[str] = Field(None)


class DetailedStatusResponse(BaseModel):
    """
    Detailed system status for monitoring and user notification.
    
    This response helps users understand:
    - Is the system fully operational?
    - What features might be slower or unavailable?
    - Should they retry later?
    """
    status: str = Field(..., example="operational")
    timestamp: datetime = Field(default_factory=now_utc)
    cache: CacheStatusResponse = Field(...)
    database: DatabaseStatusResponse = Field(...)
    overall_health: str = Field(..., example="healthy")
    user_message: str = Field(
        ...,
        example="All systems operational. Data is up to date."
    )


# =============================================================================
# ENDPOINTS
# =============================================================================

@router.get(
    "/health",
    response_model=HealthResponse,
    tags=["Health"],
    summary="Basic health check",
    description="Returns 200 if the API is running. Used by load balancers."
)
async def health_check():
    """
    Basic health check endpoint.
    
    This endpoint is used by:
    - Load balancers to determine if instance is healthy
    - Kubernetes probes (liveness/readiness)
    - Uptime monitoring services
    
    It intentionally does NOT check database/cache to:
    - Return quickly (no external calls)
    - Avoid cascading failures
    - Distinguish between "API is up" vs "dependencies are up"
    
    For detailed status including dependencies, use /api/v1/status
    """
    return HealthResponse(status="ok")


# The poller beats every minute; three missed beats means it has stopped.
POLLER_STOPPED_AFTER = timedelta(minutes=3)
# Some slack on top of three polling intervals, for a slow PurpleAir answer.
DATA_SLACK = timedelta(minutes=2)


async def data_health(session: AsyncSession, now: datetime) -> dict:
    """Is data still being collected? Each check is True, False or None (not
    applicable); ``ok`` is False when any check is False."""
    try:
        await session.execute(text("SELECT 1"))
    except Exception as e:
        logger.error(f"Data health: database unavailable ({type(e).__name__}: {e})")
        return {"ok": False, "database": False, "poller": None, "data": None,
                "last_data_at": None}

    beat = await session.get(SystemHeartbeat, "poll_tick")
    poller = bool(beat and now - beat.last_beat < POLLER_STOPPED_AFTER)

    active = (await session.execute(
        select(func.count()).select_from(PollingBox).where(PollingBox.is_active.is_(True))
    )).scalar_one()
    last = (await session.execute(
        select(func.max(PollingBox.last_success_at)).where(PollingBox.is_active.is_(True))
    )).scalar_one()
    if active == 0:
        data = None  # nothing to collect
    else:
        interval = await app_settings.get_int(session, app_settings.POLLING_INTERVAL)
        data = bool(last and now - last < timedelta(seconds=3 * interval) + DATA_SLACK)
    return {
        "ok": poller and data is not False,
        "database": True,
        "poller": poller,
        "data": data,
        "last_data_at": last.isoformat() if last else None,
    }


@router.get(
    "/api/v1/health/data",
    tags=["Health"],
    summary="Is data still being collected?",
    responses={503: {"description": "The database, the poller or new data is missing"}},
)
async def data_health_check(session: AsyncSession = Depends(get_session)):
    """200 while readings keep arriving; 503 when the database is down, the
    poller has stopped, or no area has had a successful poll for three polling
    intervals. Point the uptime monitor here: /health only says the API answers.
    Public, so it says which part failed but never why (that goes to the log)."""
    body = await data_health(session, now_utc())
    return JSONResponse(
        body,
        status_code=200 if body["ok"] else 503,
        headers={"Cache-Control": "no-store"},
    )


@router.get(
    "/api/v1/status",
    response_model=DetailedStatusResponse,
    tags=["Health"],
    summary="Detailed system status",
    description="Returns detailed status of all system components."
)
async def detailed_status(
    session: AsyncSession = Depends(get_session)
):
    """
    Detailed system status for monitoring and user notification.
    
    Checks:
    - Database connectivity
    - Cache (Redis) status
    - Overall system health
    
    Returns user-friendly messages explaining any issues.
    """
    # Check cache status
    cache_status = await cache.get_status()
    
    # Check database status
    db_connected = True
    db_error = None
    try:
        await session.execute(text("SELECT 1"))
    except Exception as e:
        db_connected = False
        db_error = GENERIC_ERROR
        logger.error(f"Status check: database unavailable ({type(e).__name__}: {e})")
    
    # Determine overall health
    if db_connected and cache_status.is_available:
        overall_health = "healthy"
        status = "operational"
        user_message = "All systems operational. Data is up to date."
    elif db_connected and not cache_status.is_available:
        overall_health = "degraded"
        status = "degraded"
        user_message = (
            "Cache service is temporarily unavailable. "
            "All data is still accessible but may load slightly slower."
        )
    elif not db_connected:
        overall_health = "unhealthy"
        status = "error"
        user_message = (
            "Database is unavailable. "
            "Some features may not work. Please try again later."
        )
    else:
        overall_health = "unknown"
        status = "unknown"
        user_message = "System status could not be determined."
    
    return DetailedStatusResponse(
        status=status,
        timestamp=now_utc(),
        cache=CacheStatusResponse(
            health=cache_status.health.value,
            is_available=cache_status.is_available,
            last_successful_connection=(
                cache_status.last_successful_connection.isoformat()
                if cache_status.last_successful_connection else None
            ),
            last_error=_public_error(cache_status.last_error),
            available_without_cache=cache_status.available_without_cache,
            unavailable_without_cache=cache_status.unavailable_without_cache,
            message=cache_status._get_user_message(),
        ),
        database=DatabaseStatusResponse(
            is_connected=db_connected,
            pool_size=10,  # From config
            last_error=db_error,
        ),
        overall_health=overall_health,
        user_message=user_message,
    )


@router.get(
    "/api/v1/cache/status",
    response_model=CacheStatusResponse,
    tags=["Health"],
    summary="Cache status only",
    description="Returns just the cache status for quick checks."
)
async def cache_status_only():
    """
    Get cache (Redis) status for user notification.
    
    This endpoint is useful for:
    - Frontend polling to show cache status
    - Monitoring specifically the cache
    - Debugging cache issues
    """
    status = await cache.get_status()
    return CacheStatusResponse(
        health=status.health.value,
        is_available=status.is_available,
        last_successful_connection=(
            status.last_successful_connection.isoformat()
            if status.last_successful_connection else None
        ),
        last_error=_public_error(status.last_error),
        available_without_cache=status.available_without_cache,
        unavailable_without_cache=status.unavailable_without_cache,
        message=status._get_user_message(),
    )
