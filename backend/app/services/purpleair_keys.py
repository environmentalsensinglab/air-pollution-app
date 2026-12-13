"""
PurpleAir keys: encrypted storage, the live check, and which key the poller
uses.

Keys are encrypted with ENCRYPTION_KEY (MultiFernet: the first key encrypts,
every listed key decrypts, so it can be rotated). Without ENCRYPTION_KEY no
key can be stored and the poller keeps using PURPLEAIR_API_KEY from the
environment.
"""

import logging
from dataclasses import dataclass
from typing import Optional

import httpx
from cryptography.fernet import Fernet, InvalidToken, MultiFernet
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.purpleair_config import PURPLEAIR_API_BASE_URL, PURPLEAIR_API_KEY
from app.models.purpleair_key import PurpleAirKey

logger = logging.getLogger(__name__)

PLACEHOLDER_KEYS = {"", "your-purpleair-api-key-here", "your-api-key-here"}


class PurpleAirKeyError(Exception):
    """A key that can't be stored or used; [code] is translatable."""

    def __init__(self, code: str, status: int = 400):
        super().__init__(code)
        self.code = code
        self.status = status


def _fernet() -> MultiFernet:
    keys = [k.strip() for k in settings.data_encryption_keys.split(",") if k.strip()]
    if not keys:
        raise PurpleAirKeyError("encryption_key_missing", 503)
    try:
        return MultiFernet([Fernet(k.encode()) for k in keys])
    except ValueError:
        raise PurpleAirKeyError("encryption_key_invalid", 503)


def encryption_ready() -> bool:
    try:
        _fernet()
        return True
    except PurpleAirKeyError:
        return False


def encrypt(plain: str) -> str:
    return _fernet().encrypt(plain.encode()).decode()


def decrypt(token: str) -> str:
    try:
        return _fernet().decrypt(token.encode()).decode()
    except InvalidToken:
        raise PurpleAirKeyError("encryption_key_changed", 503)


def hint(plain: str) -> str:
    return plain[-4:]


# ------------------------------------------------------------- PurpleAir

async def purpleair_get(path: str, key: str, params: Optional[dict] = None) -> httpx.Response:
    """One GET to PurpleAir with [key]. Replaced in tests."""
    async with httpx.AsyncClient(timeout=20) as client:
        return await client.get(f"{PURPLEAIR_API_BASE_URL}{path}", params=params,
                                headers={"X-API-Key": key})


@dataclass
class KeyCheck:
    key_type: str
    remaining_points: Optional[int] = None


async def check(key: str) -> KeyCheck:
    """
    Ask PurpleAir whether [key] works and is a read key. Raises PurpleAirKeyError
    with key_rejected, key_not_read or purpleair_unreachable.
    """
    try:
        r = await purpleair_get("/keys", key)
    except httpx.HTTPError:
        raise PurpleAirKeyError("purpleair_unreachable", 502)
    if r.status_code in (401, 403):
        raise PurpleAirKeyError("key_rejected")
    if r.status_code != 200:
        raise PurpleAirKeyError("purpleair_unreachable", 502)
    key_type = str(r.json().get("api_key_type", "")).upper()
    if key_type != "READ":
        raise PurpleAirKeyError("key_not_read")
    return KeyCheck(key_type=key_type, remaining_points=await remaining_points(key))


async def remaining_points(key: str) -> Optional[int]:
    """The organization's remaining PurpleAir points, if PurpleAir says."""
    try:
        r = await purpleair_get("/organization", key)
        if r.status_code == 200:
            value = r.json().get("remaining_points")
            return int(value) if value is not None else None
    except (httpx.HTTPError, ValueError, TypeError):
        pass
    return None


# ------------------------------------------------------- the key in use

@dataclass
class ActiveKey:
    key: str
    source: str  # "database" or "environment" (or "none")
    hint: str
    label: Optional[str] = None


async def active_key(db: AsyncSession) -> ActiveKey:
    """The key the poller should use now: the active stored key, else the environment's."""
    row = (await db.execute(
        select(PurpleAirKey).where(PurpleAirKey.is_active.is_(True))
    )).scalar_one_or_none()
    if row is not None:
        try:
            plain = decrypt(row.encrypted_key)
            return ActiveKey(plain, "database", row.key_hint, row.label)
        except PurpleAirKeyError as e:
            logger.error(f"Active PurpleAir key can't be decrypted ({e.code}); using the environment key")
    env = PURPLEAIR_API_KEY if PURPLEAIR_API_KEY not in PLACEHOLDER_KEYS else ""
    return ActiveKey(env, "environment" if env else "none", hint(env) if env else "")
