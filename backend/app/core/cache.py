"""
Redis Cache Layer with Graceful Degradation

This module provides caching functionality for the application with:
- Async Redis client (aioredis/redis-py async)
- Automatic fallback when Redis is unavailable
- Status tracking for user notification
- Type-safe cache operations

DESIGN PRINCIPLES:
1. GRACEFUL DEGRADATION: App works without Redis (slower, but functional)
2. USER NOTIFICATION: Status endpoint tells users what's available
3. TRANSPARENT: Calling code doesn't need to handle Redis errors
4. ASYNC-NATIVE: All operations are async for FastAPI compatibility

CACHE STRATEGY:
- Global cache (not per-user): All users see same sensor data
- TTL matches polling interval (5 min default)
- Key patterns: "sensors:list", "readings:{sensor_id}:latest", etc.

THREAD SAFETY:
- Redis operations are atomic
- Connection pool handles concurrent access
- No shared mutable state between requests

USAGE:
    from app.core.cache import cache, CacheStatus
    
    # Get with fallback
    data = await cache.get("sensors:list")
    if data is None:
        data = await fetch_from_db()
        await cache.set("sensors:list", data)
    
    # Check status
    status = await cache.get_status()
    if not status.is_available:
        # Notify user about degraded mode
"""

import json
import logging
from datetime import datetime
from typing import Any, Optional, TypeVar, Generic
from dataclasses import dataclass, field
from enum import Enum

# Use redis-py with async support (redis>=4.2.0)
import redis.asyncio as redis
from redis.exceptions import RedisError, ConnectionError as RedisConnectionError

from app.core.config import settings
from app.core.time import now_utc


logger = logging.getLogger(__name__)


# =============================================================================
# CACHE STATUS TRACKING
# =============================================================================

class CacheHealth(str, Enum):
    """
    Cache health states for user notification.
    """
    HEALTHY = "healthy"           # Redis connected, cache working
    DEGRADED = "degraded"         # Redis was connected, now failing
    UNAVAILABLE = "unavailable"   # Redis never connected or fully down


@dataclass
class CacheStatus:
    """
    Current cache status for user notification.
    
    Attributes:
        health: Current health state
        is_available: Quick boolean check
        last_successful_connection: When cache last worked
        last_error: Most recent error message (if any)
        available_without_cache: List of features still available
        unavailable_without_cache: Features that are slower/degraded
    """
    health: CacheHealth
    is_available: bool
    last_successful_connection: Optional[datetime] = None
    last_error: Optional[str] = None
    
    # User-friendly lists of what works/doesn't work
    available_without_cache: list[str] = field(default_factory=lambda: [
        "Sensor data (from database)",
        "Historical readings",
        "AQI calculations",
        "Admin operations",
    ])
    unavailable_without_cache: list[str] = field(default_factory=lambda: [
        "Fast map loading (cached sensor list)",
        "Quick sensor status checks",
    ])
    
    def to_dict(self) -> dict:
        """Convert to dict for API response."""
        return {
            "health": self.health.value,
            "is_available": self.is_available,
            "last_successful_connection": (
                self.last_successful_connection.isoformat()
                if self.last_successful_connection else None
            ),
            "last_error": self.last_error,
            "available_without_cache": self.available_without_cache,
            "unavailable_without_cache": self.unavailable_without_cache,
            "message": self._get_user_message(),
        }
    
    def _get_user_message(self) -> str:
        """Get user-friendly status message."""
        if self.health == CacheHealth.HEALTHY:
            return "All systems operational"
        elif self.health == CacheHealth.DEGRADED:
            return (
                "Cache service is experiencing issues. "
                "Data is still available but may load slower."
            )
        else:
            return (
                "Cache service is unavailable. "
                "Data is being fetched directly from the database."
            )


# =============================================================================
# CACHE KEY PATTERNS
# =============================================================================

class CacheKeys:
    """
    Centralized cache key patterns.
    
    Using a class prevents typos and makes key management easier.
    """
    # Sensor list for map
    # Bump the version whenever the shape of the list changes, so a deploy never
    # serves a copy cached by the previous version.
    SENSORS_LIST = "sensors:list:v3"  # v3: stored as the encoded JSON text
    
    # Latest reading per sensor (for map markers)
    @staticmethod
    def sensor_latest(sensor_id: str) -> str:
        return f"sensors:{sensor_id}:latest"
    
    # Readings for time range (rarely cached, DB is fast with indexes)
    @staticmethod
    def readings_range(sensor_id: str, start: str, end: str) -> str:
        return f"readings:{sensor_id}:{start}:{end}"
    
    # Map data (all sensors with latest readings)
    MAP_DATA = "map:data"


# =============================================================================
# ASYNC CACHE CLASS
# =============================================================================

T = TypeVar('T')


class AsyncCache:
    """
    Async Redis cache with graceful degradation.
    
    IMPORTANT: This class never raises exceptions to calling code.
    All Redis errors are caught, logged, and result in None/False returns.
    """
    
    def __init__(self, redis_url: str, default_ttl: int = 300):
        """
        Initialize cache with connection settings.
        
        Args:
            redis_url: Redis connection URL (e.g., "redis://localhost:6379/0")
            default_ttl: Default TTL in seconds (default: 5 minutes)
        """
        self._redis_url = redis_url
        self._default_ttl = default_ttl
        self._client: Optional[redis.Redis] = None
        self._last_successful: Optional[datetime] = None
        self._last_error: Optional[str] = None
        self._connection_attempted = False
    
    async def _get_client(self) -> Optional[redis.Redis]:
        """
        Get or create Redis client.
        
        Returns None if connection fails (graceful degradation).
        """
        if self._client is not None:
            return self._client
        
        self._connection_attempted = True
        
        try:
            # Create connection pool for concurrent access
            self._client = redis.from_url(
                self._redis_url,
                encoding="utf-8",
                decode_responses=True,
                socket_timeout=5.0,      # Fast timeout for responsiveness
                socket_connect_timeout=5.0,
                retry_on_timeout=True,
            )
            
            # Test connection
            await self._client.ping()
            
            self._last_successful = now_utc()
            self._last_error = None
            logger.info("Redis cache connected successfully")
            
            return self._client
            
        except (RedisError, RedisConnectionError, OSError) as e:
            self._last_error = str(e)
            self._client = None
            logger.warning(f"Redis cache unavailable: {e}")
            return None
    
    async def get_status(self) -> CacheStatus:
        """
        Get current cache status for user notification.
        
        Returns:
            CacheStatus with health info and user-friendly messages
        """
        client = await self._get_client()
        
        if client is not None:
            try:
                await client.ping()
                return CacheStatus(
                    health=CacheHealth.HEALTHY,
                    is_available=True,
                    last_successful_connection=self._last_successful,
                    last_error=None,
                )
            except (RedisError, RedisConnectionError) as e:
                self._last_error = str(e)
                self._client = None
        
        # Determine if degraded (was working) or unavailable (never worked)
        if self._last_successful is not None:
            health = CacheHealth.DEGRADED
        else:
            health = CacheHealth.UNAVAILABLE
        
        return CacheStatus(
            health=health,
            is_available=False,
            last_successful_connection=self._last_successful,
            last_error=self._last_error,
        )
    
    async def get(self, key: str) -> Optional[Any]:
        """
        Get value from cache.
        
        Args:
            key: Cache key
        
        Returns:
            Cached value (deserialized from JSON) or None if not found/error
        """
        client = await self._get_client()
        if client is None:
            return None
        
        try:
            value = await client.get(key)
            if value is None:
                return None
            
            # Deserialize JSON
            return json.loads(value)
            
        except (RedisError, json.JSONDecodeError) as e:
            logger.warning(f"Cache get error for key '{key}': {e}")
            self._last_error = str(e)
            return None
    
    async def set(
        self,
        key: str,
        value: Any,
        ttl: Optional[int] = None
    ) -> bool:
        """
        Set value in cache.
        
        Args:
            key: Cache key
            value: Value to cache (must be JSON-serializable)
            ttl: TTL in seconds (uses default if not specified)
        
        Returns:
            True if successful, False if cache unavailable/error
        """
        client = await self._get_client()
        if client is None:
            return False
        
        try:
            # Serialize to JSON
            serialized = json.dumps(value, default=str)
            
            # Set with TTL
            await client.setex(
                key,
                ttl or self._default_ttl,
                serialized
            )
            
            self._last_successful = now_utc()
            return True
            
        except (RedisError, TypeError) as e:
            logger.warning(f"Cache set error for key '{key}': {e}")
            self._last_error = str(e)
            return False
    
    async def delete(self, key: str) -> bool:
        """
        Delete key from cache.
        
        Args:
            key: Cache key to delete
        
        Returns:
            True if deleted, False if not found or error
        """
        client = await self._get_client()
        if client is None:
            return False
        
        try:
            result = await client.delete(key)
            return result > 0
        except RedisError as e:
            logger.warning(f"Cache delete error for key '{key}': {e}")
            self._last_error = str(e)
            return False
    
    async def invalidate_pattern(self, pattern: str) -> int:
        """
        Delete all keys matching a pattern.
        
        Use with caution - KEYS command can be slow on large datasets.
        For production, consider using SCAN instead.
        
        Args:
            pattern: Glob-style pattern (e.g., "sensors:*")
        
        Returns:
            Number of keys deleted (0 if error or none found)
        """
        client = await self._get_client()
        if client is None:
            return 0
        
        try:
            # Use SCAN for production-safe pattern matching
            deleted = 0
            async for key in client.scan_iter(match=pattern):
                await client.delete(key)
                deleted += 1
            
            return deleted
            
        except RedisError as e:
            logger.warning(f"Cache invalidate pattern error '{pattern}': {e}")
            self._last_error = str(e)
            return 0
    
    async def close(self):
        """Close Redis connection (for cleanup)."""
        if self._client is not None:
            await self._client.close()
            self._client = None


# =============================================================================
# GLOBAL CACHE INSTANCE
# =============================================================================

# Single cache instance for the application
# Initialized with settings from config.py
cache = AsyncCache(
    redis_url=settings.redis_url,
    default_ttl=settings.cache_ttl_seconds,
)


# =============================================================================
# CACHE DECORATORS (Optional - for future use)
# =============================================================================

def cached(key_func, ttl: Optional[int] = None):
    """
    Decorator for caching function results.
    
    Usage:
        @cached(lambda sensor_id: f"sensors:{sensor_id}:data", ttl=300)
        async def get_sensor_data(sensor_id: str) -> dict:
            ...
    
    Note: Not implementing fully now - will add when needed.
    The manual get/set pattern is clearer for our current use case.
    """
    # TODO: Implement if decorator pattern becomes useful
    pass


# =============================================================================
# CONVENIENCE FUNCTIONS
# =============================================================================

async def get_or_set(
    key: str,
    factory,
    ttl: Optional[int] = None,
    cache_if=None,
) -> Any:
    """
    Get from cache or compute and cache.
    
    This is the most common caching pattern:
    1. Try to get from cache
    2. If miss, call factory function
    3. Cache the result
    4. Return the result
    
    Args:
        key: Cache key
        factory: Async function to call on cache miss
        ttl: Optional TTL override
        cache_if: Optional predicate; the computed value is stored only when
            it returns True (e.g. ``bool`` to skip caching empty results)
    
    Returns:
        Cached or computed value
    
    Example:
        sensors = await get_or_set(
            CacheKeys.SENSORS_LIST,
            lambda: repo.get_all_sensors(),
            ttl=300
        )
    """
    # Try cache first
    cached_value = await cache.get(key)
    if cached_value is not None:
        return cached_value
    
    # Cache miss - compute value
    if callable(factory):
        value = await factory()
    else:
        value = factory
    
    if cache_if is None or cache_if(value):
        await cache.set(key, value, ttl)
    
    return value
