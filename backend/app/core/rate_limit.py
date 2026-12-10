"""
Rate limits shared by every API process (Redis fixed windows).

Used where guessing or flooding matters: login, password reset, invitation
links. Keys hold a keyed hash of the IP address or email, never the value
itself, and expire with their window.

If Redis is down, requests are allowed (and a warning is logged): a cache
outage must not lock everyone out. Account lockout in the database still
protects passwords.
"""

import hashlib
import hmac
import logging
from dataclasses import dataclass
from typing import Optional

import redis.asyncio as redis
from fastapi import HTTPException, status

from app.core.config import settings

logger = logging.getLogger(__name__)

_client: Optional[redis.Redis] = None


def _redis() -> redis.Redis:
    global _client
    if _client is None:
        _client = redis.from_url(settings.redis_url, socket_connect_timeout=1, socket_timeout=1)
    return _client


async def close() -> None:
    global _client
    if _client is not None:
        await _client.aclose()
        _client = None


def _fingerprint(value: str) -> str:
    """Keyed hash: the same value gives the same key, but the key does not reveal it."""
    return hmac.new(settings.secret_key.encode(), value.lower().encode(), hashlib.sha256).hexdigest()[:32]


@dataclass(frozen=True)
class Limit:
    name: str
    limit: int
    window_seconds: int


# Login: per address and per account. Five wrong passwords also lock the
# account in the database; these limits stop spraying many accounts.
LOGIN_PER_IP = Limit("login-ip", 20, 15 * 60)
LOGIN_PER_EMAIL = Limit("login-email", 10, 15 * 60)
# Emails we send on request: keep inboxes and the sending account safe.
RESET_PER_IP = Limit("reset-ip", 5, 60 * 60)
RESET_PER_EMAIL = Limit("reset-email", 3, 60 * 60)
# Opening or using an invitation / reset link.
TOKEN_PER_IP = Limit("token-ip", 30, 15 * 60)
# Researcher data exports, per account.
EXPORT_PER_USER = Limit("export-user", 20, 60 * 60)


async def hit(limit: Limit, value: str) -> Optional[int]:
    """
    Count one request for [value] against [limit].
    Returns None when allowed, or the seconds to wait when over the limit.
    """
    key = f"rl:{limit.name}:{_fingerprint(value)}"
    try:
        client = _redis()
        pipe = client.pipeline()
        pipe.incr(key)
        pipe.ttl(key)
        count, ttl = await pipe.execute()
        if ttl is None or ttl < 0:
            await client.expire(key, limit.window_seconds)
            ttl = limit.window_seconds
        if count > limit.limit:
            return max(int(ttl), 1)
        return None
    except Exception as e:  # Redis down: allow, see module docstring
        logger.warning(f"Rate limit check skipped ({type(e).__name__})")
        return None


async def enforce(limit: Limit, value: str) -> None:
    """Raise 429 with Retry-After when [value] is over [limit]."""
    wait = await hit(limit, value)
    if wait is not None:
        logger.info(f"Rate limited: {limit.name}")
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many attempts. Please wait and try again.",
            headers={"Retry-After": str(wait)},
        )
