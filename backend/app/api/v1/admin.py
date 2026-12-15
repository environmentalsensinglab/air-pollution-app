"""
Administrator endpoints (admin role only): users, PurpleAir keys, polling
areas, sensors, settings, system status and the activity log.

Every change is written to the activity log (never a key, code or
password). Errors carry a stable code in `detail` that the app translates.
"""

import hashlib
import hmac
import logging
import secrets
from datetime import datetime, timedelta
from typing import Annotated, List, Literal, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from pydantic import BaseModel, EmailStr, Field, model_validator
from sqlalchemy import func, select, text, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import mailer
from app.core.cache import cache
from app.core.config import settings
from app.core.database import get_session
from app.core.purpleair_config import SELECTED_FIELDS
from app.core.security import SecurityService
from app.core.time import now_utc
from app.dependencies import require_admin
from app.models.polling import PollingBox, PollRun, SystemHeartbeat
from app.models.purpleair_key import PurpleAirKey
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.models.user import AuditLog, OneTimeCode, User
from app.services import accounts, app_settings, purpleair_keys, sensor_list
from app.services.accounts import AccountError
from app.services.purpleair_keys import PurpleAirKeyError

logger = logging.getLogger(__name__)
router = APIRouter()

Db = Annotated[AsyncSession, Depends(get_session)]
Admin = Annotated[User, Depends(require_admin)]


def _iso(value: Optional[datetime]) -> Optional[str]:
    return value.isoformat() if value else None


def _fail(code: str, status_code: int = 400):
    raise HTTPException(status_code, detail=code)


# ===================================================================== users

class UserRow(BaseModel):
    id: UUID
    email: str
    full_name: str
    organization: Optional[str] = None
    role: str
    status: str = Field(..., description="invited, active or deactivated")
    created_at: str
    last_login: Optional[str] = None

    @classmethod
    def of(cls, user: User) -> "UserRow":
        return cls(
            id=user.id,
            email=user.email,
            full_name=user.full_name,
            organization=user.organization,
            role=user.role,
            status=user.status,
            created_at=user.created_at.isoformat(),
            last_login=user.last_login.isoformat() if user.last_login else None,
        )


class InviteRequest(BaseModel):
    email: EmailStr
    full_name: str = Field(..., min_length=1, max_length=255)
    role: Literal["researcher", "admin"] = "researcher"
    organization: Optional[str] = Field(None, max_length=255)


class UserChange(BaseModel):
    role: Optional[Literal["researcher", "admin"]] = None
    active: Optional[bool] = Field(None, description="false deactivates (and logs out everywhere); true restores")


@router.get("/users", response_model=List[UserRow])
async def list_users(admin: Admin, db: Db):
    result = await db.execute(select(User).order_by(User.created_at))
    return [UserRow.of(u) for u in result.scalars().all()]


@router.post("/users/invite", response_model=UserRow, status_code=status.HTTP_201_CREATED)
async def invite_user(body: InviteRequest, admin: Admin, db: Db):
    """
    Create an account and email the person a link to choose a password.
    Inviting a pending address again sends a new link (the old one stops
    working).
    """
    try:
        user = await accounts.invite(
            db, admin, body.email, body.full_name, role=body.role, organization=body.organization
        )
    except AccountError as e:
        raise HTTPException(status_code=e.status, detail=e.code)
    except mailer.EmailError:
        # The account exists; inviting again sends a fresh link.
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, detail="email_failed")
    return UserRow.of(user)


async def _other_active_admins(db: AsyncSession, user_id: UUID) -> int:
    return (await db.execute(
        select(func.count()).select_from(User).where(
            User.role == "admin", User.id != user_id,
            User.is_active.is_(True), User.deactivated_at.is_(None),
        )
    )).scalar_one()


@router.patch("/users/{user_id}", response_model=UserRow)
async def change_user(user_id: UUID, body: UserChange, admin: Admin, db: Db):
    """
    Change a role, or deactivate or restore an account. You can't change
    your own account here, and the last administrator always stays one.
    """
    user = await db.get(User, user_id)
    if user is None:
        _fail("not_found", 404)
    if user.id == admin.id:
        _fail("not_yourself", 409)
    losing_admin = user.role == "admin" and (body.role == "researcher" or body.active is False)
    if losing_admin and await _other_active_admins(db, user.id) == 0:
        _fail("last_admin", 409)

    if body.role is not None and body.role != user.role:
        await accounts.audit(db, "user_role_changed", actor=admin.id, target_type="user", target_id=user.id,
                             details={"from": user.role, "to": body.role}, commit=False)
        user.role = body.role
    ended = False
    if body.active is False and user.deactivated_at is None:
        user.deactivated_at = now_utc()
        ended = True
        await accounts.audit(db, "user_deactivated", actor=admin.id, target_type="user", target_id=user.id,
                             commit=False)
    elif body.active is True and user.deactivated_at is not None:
        user.deactivated_at = None
        await accounts.audit(db, "user_reactivated", actor=admin.id, target_type="user", target_id=user.id,
                             commit=False)
    await db.commit()
    if ended:
        await SecurityService(db).end_sessions(user.id, "deactivated")
    await db.refresh(user)
    return UserRow.of(user)


# ============================================================ PurpleAir keys

class KeyRow(BaseModel):
    id: UUID
    label: str
    hint: str = Field(..., description="Last 4 characters")
    is_active: bool
    created_at: str
    last_checked_at: Optional[str] = None
    last_check_ok: Optional[bool] = None
    deactivated_at: Optional[str] = None

    @classmethod
    def of(cls, k: PurpleAirKey) -> "KeyRow":
        return cls(id=k.id, label=k.label, hint=k.key_hint, is_active=k.is_active,
                   created_at=k.created_at.isoformat(), last_checked_at=_iso(k.last_checked_at),
                   last_check_ok=k.last_check_ok, deactivated_at=_iso(k.deactivated_at))


class NewKey(BaseModel):
    label: str = Field(..., min_length=1, max_length=100)
    key: str = Field(..., min_length=8, max_length=100)
    activate: bool = True


def _key_error(e: PurpleAirKeyError):
    raise HTTPException(e.status, detail=e.code)


async def _activate(db: AsyncSession, row: PurpleAirKey) -> None:
    await db.execute(update(PurpleAirKey).where(PurpleAirKey.id != row.id, PurpleAirKey.is_active.is_(True))
                     .values(is_active=False, deactivated_at=now_utc()))
    await db.flush()
    row.is_active = True
    row.deactivated_at = None


@router.get("/keys")
async def list_keys(admin: Admin, db: Db):
    """Stored keys (never the keys themselves) and which key the poller uses now."""
    rows = (await db.execute(select(PurpleAirKey).order_by(PurpleAirKey.created_at.desc()))).scalars().all()
    in_use = await purpleair_keys.active_key(db)
    return {
        "keys": [KeyRow.of(k) for k in rows],
        "in_use": {"source": in_use.source, "hint": in_use.hint, "label": in_use.label},
        "encryption_ready": purpleair_keys.encryption_ready(),
    }


@router.post("/keys", status_code=status.HTTP_201_CREATED)
async def add_key(body: NewKey, admin: Admin, db: Db):
    """
    Check the key with PurpleAir (it must be a read key), store it encrypted
    and, by default, make it the one the poller uses from its next run.
    """
    plain = body.key.strip()
    try:
        encrypted = purpleair_keys.encrypt(plain)  # fails early without ENCRYPTION_KEY
        checked = await purpleair_keys.check(plain)
    except PurpleAirKeyError as e:
        _key_error(e)
    now = now_utc()
    row = PurpleAirKey(label=body.label.strip(), encrypted_key=encrypted, key_hint=purpleair_keys.hint(plain),
                       created_by=admin.id, created_at=now, last_checked_at=now, last_check_ok=True,
                       is_active=False)
    db.add(row)
    await db.flush()
    if body.activate:
        await _activate(db, row)
    await accounts.audit(db, "purpleair_key_added", actor=admin.id, target_type="purpleair_key", target_id=row.id,
                         details={"hint": row.key_hint, "active": body.activate}, commit=False)
    await db.commit()
    return {"key": KeyRow.of(row), "remaining_points": checked.remaining_points}


async def _key_row(db: AsyncSession, key_id: UUID) -> PurpleAirKey:
    row = await db.get(PurpleAirKey, key_id)
    if row is None:
        _fail("not_found", 404)
    return row


@router.post("/keys/{key_id}/check")
async def check_key(key_id: UUID, admin: Admin, db: Db):
    """Ask PurpleAir again whether this key works."""
    row = await _key_row(db, key_id)
    try:
        checked = await purpleair_keys.check(purpleair_keys.decrypt(row.encrypted_key))
        row.last_check_ok = True
        result = {"ok": True, "remaining_points": checked.remaining_points}
    except PurpleAirKeyError as e:
        if e.code not in ("key_rejected", "key_not_read"):
            _key_error(e)  # can't tell: PurpleAir unreachable or our encryption key changed
        row.last_check_ok = False
        result = {"ok": False, "reason": e.code}
    row.last_checked_at = now_utc()
    await db.commit()
    return {**result, "key": KeyRow.of(row)}


@router.post("/keys/{key_id}/activate", response_model=KeyRow)
async def activate_key(key_id: UUID, admin: Admin, db: Db):
    """Use this key from the poller's next run (checked with PurpleAir first)."""
    row = await _key_row(db, key_id)
    try:
        await purpleair_keys.check(purpleair_keys.decrypt(row.encrypted_key))
    except PurpleAirKeyError as e:
        _key_error(e)
    row.last_checked_at, row.last_check_ok = now_utc(), True
    await _activate(db, row)
    await accounts.audit(db, "purpleair_key_activated", actor=admin.id, target_type="purpleair_key",
                         target_id=row.id, details={"hint": row.key_hint}, commit=False)
    await db.commit()
    return KeyRow.of(row)


@router.post("/keys/{key_id}/deactivate", response_model=KeyRow)
async def deactivate_key(key_id: UUID, admin: Admin, db: Db):
    """Stop using this key; the poller falls back to PURPLEAIR_API_KEY if set."""
    row = await _key_row(db, key_id)
    if row.is_active:
        row.is_active = False
        row.deactivated_at = now_utc()
        await accounts.audit(db, "purpleair_key_deactivated", actor=admin.id, target_type="purpleair_key",
                             target_id=row.id, details={"hint": row.key_hint}, commit=False)
        await db.commit()
    return KeyRow.of(row)


@router.delete("/keys/{key_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_key(key_id: UUID, admin: Admin, db: Db):
    """Delete a key that is not in use."""
    row = await _key_row(db, key_id)
    if row.is_active:
        _fail("key_in_use", 409)
    await accounts.audit(db, "purpleair_key_deleted", actor=admin.id, target_type="purpleair_key",
                         target_id=row.id, details={"hint": row.key_hint}, commit=False)
    await db.delete(row)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ============================================================= polling areas

# Larger areas cost many points per poll; draw several instead.
MAX_AREA_DEGREES = 2.0
FIELDS_PER_POLL = len(SELECTED_FIELDS.split(","))


class Bounds(BaseModel):
    north: float = Field(..., ge=-90, le=90)
    south: float = Field(..., ge=-90, le=90)
    east: float = Field(..., ge=-180, le=180)
    west: float = Field(..., ge=-180, le=180)

    @model_validator(mode="after")
    def _shape(self):
        if self.north <= self.south or self.east <= self.west:
            raise ValueError("north must be above south and east right of west")
        if self.north - self.south > MAX_AREA_DEGREES or self.east - self.west > MAX_AREA_DEGREES:
            raise ValueError(f"an area can span at most {MAX_AREA_DEGREES} degrees each way")
        return self


class NewArea(Bounds):
    name: str = Field(..., min_length=1, max_length=100)
    active: bool = True


class AreaChange(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=100)
    bounds: Optional[Bounds] = None
    active: Optional[bool] = None


async def _sensors_inside(db: AsyncSession, b) -> int:
    return (await db.execute(select(func.count()).select_from(Sensor).where(
        Sensor.lat.between(b.south, b.north), Sensor.lon.between(b.west, b.east)
    ))).scalar_one()


async def _area_row(db: AsyncSession, box: PollingBox) -> dict:
    return {
        "id": box.id, "name": box.name, "north": box.north, "south": box.south,
        "east": box.east, "west": box.west, "active": box.is_active,
        "sensors_stored": await _sensors_inside(db, box),
        "last_poll_at": _iso(box.last_poll_at), "last_success_at": _iso(box.last_success_at),
        "last_status": box.last_status, "last_sensor_count": box.last_sensor_count,
        "consecutive_failures": box.consecutive_failures,
    }


async def _name_free(db: AsyncSession, name: str, except_id: Optional[UUID] = None) -> None:
    stmt = select(PollingBox.id).where(func.lower(PollingBox.name) == name.strip().lower())
    if except_id is not None:
        stmt = stmt.where(PollingBox.id != except_id)
    if (await db.execute(stmt)).first() is not None:
        _fail("name_taken", 409)


@router.get("/areas")
async def list_areas(admin: Admin, db: Db):
    boxes = (await db.execute(select(PollingBox).order_by(PollingBox.sort_order, PollingBox.name))).scalars().all()
    return [await _area_row(db, b) for b in boxes]


@router.post("/areas/estimate")
async def estimate_area(body: Bounds, admin: Admin, db: Db):
    """
    Before saving: how many outdoor sensors PurpleAir has in the area and an
    upper estimate of the points polling it would use (sensors x fields per
    poll x polls per month). Costs PurpleAir a few points.
    """
    key = await purpleair_keys.active_key(db)
    if not key.key:
        _fail("no_purpleair_key", 409)
    params = {"fields": "name", "location_type": 0, "nwlat": body.north, "nwlng": body.west,
              "selat": body.south, "selng": body.east}
    try:
        r = await purpleair_keys.purpleair_get("/sensors", key.key, params)
    except Exception:
        _fail("purpleair_unreachable", 502)
    if r.status_code != 200:
        _fail("purpleair_unreachable", 502)
    sensors = len(r.json().get("data", []))
    interval = await app_settings.get_int(db, app_settings.POLLING_INTERVAL)
    polls = int(30 * 86400 / interval)
    return {
        "sensors": sensors,
        "sensors_stored": await _sensors_inside(db, body),
        "fields_per_poll": FIELDS_PER_POLL,
        "polling_interval_seconds": interval,
        "polls_per_month": polls,
        "points_per_month_estimate": sensors * FIELDS_PER_POLL * polls,
        "remaining_points": await purpleair_keys.remaining_points(key.key),
    }


@router.post("/areas", status_code=status.HTTP_201_CREATED)
async def add_area(body: NewArea, admin: Admin, db: Db):
    """Save an area; the poller polls it from its next run (within a minute)."""
    await _name_free(db, body.name)
    box = PollingBox(name=body.name.strip(), north=body.north, south=body.south, east=body.east,
                     west=body.west, is_active=body.active, sort_order=0, consecutive_failures=0)
    db.add(box)
    await db.flush()
    await accounts.audit(db, "area_added", actor=admin.id, target_type="polling_area", target_id=box.id,
                         details={"name": box.name, "active": box.is_active}, commit=False)
    await db.commit()
    await db.refresh(box)
    await sensor_list.invalidate()  # which sensors are public depends on the areas
    return await _area_row(db, box)


async def _box(db: AsyncSession, area_id: UUID) -> PollingBox:
    box = await db.get(PollingBox, area_id)
    if box is None:
        _fail("not_found", 404)
    return box


@router.patch("/areas/{area_id}")
async def change_area(area_id: UUID, body: AreaChange, admin: Admin, db: Db):
    """Rename, move or resize, pause (active=false) or resume an area."""
    box = await _box(db, area_id)
    changed = {}
    if body.name is not None and body.name.strip() != box.name:
        await _name_free(db, body.name, except_id=box.id)
        box.name = body.name.strip()
        changed["name"] = box.name
    if body.bounds is not None:
        box.north, box.south, box.east, box.west = (body.bounds.north, body.bounds.south,
                                                    body.bounds.east, body.bounds.west)
        changed["bounds"] = True
    if body.active is not None and body.active != box.is_active:
        box.is_active = body.active
        changed["active"] = body.active
        if body.active:
            box.next_poll_at = None  # poll at the next run
    if changed:
        await accounts.audit(db, "area_changed", actor=admin.id, target_type="polling_area", target_id=box.id,
                             details=changed, commit=False)
        await db.commit()
        await db.refresh(box)
        await sensor_list.invalidate()
    return await _area_row(db, box)


@router.delete("/areas/{area_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_area(area_id: UUID, admin: Admin, db: Db):
    """Stop polling this area for good. Its sensors and readings stay."""
    box = await _box(db, area_id)
    await accounts.audit(db, "area_deleted", actor=admin.id, target_type="polling_area", target_id=box.id,
                         details={"name": box.name}, commit=False)
    await db.delete(box)
    await db.commit()
    await sensor_list.invalidate()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# =================================================================== sensors

class SensorChange(BaseModel):
    display_name: Optional[str] = Field(None, max_length=100, description="Empty restores PurpleAir's name")
    hidden: Optional[bool] = None


def _sensor_row(s: Sensor, last: Optional[datetime]) -> dict:
    return {
        "sensor_index": s.provider_sensor_id, "purpleair_name": s.name, "display_name": s.display_name,
        "latitude": s.lat, "longitude": s.lon, "hidden": s.is_hidden, "last_reading": _iso(last),
    }


@router.get("/sensors")
async def list_sensors(admin: Admin, db: Db):
    last = (select(Reading.timestamp).where(Reading.sensor_id == Sensor.id)
            .order_by(Reading.timestamp.desc()).limit(1).scalar_subquery())
    rows = (await db.execute(select(Sensor, last).order_by(Sensor.provider_sensor_id))).all()
    return [_sensor_row(s, t) for s, t in rows]


@router.patch("/sensors/{sensor_index}")
async def change_sensor(sensor_index: int, body: SensorChange, admin: Admin, db: Db):
    """Rename a sensor for the map, or hide it from everyone but researchers."""
    sensor = (await db.execute(
        select(Sensor).where(Sensor.provider_sensor_id == sensor_index)
    )).scalar_one_or_none()
    if sensor is None:
        _fail("not_found", 404)
    changed = {}
    if "display_name" in body.model_fields_set:
        name = (body.display_name or "").strip() or None
        if name != sensor.display_name:
            sensor.display_name = name
            changed["display_name"] = name
    if body.hidden is not None and body.hidden != sensor.is_hidden:
        sensor.is_hidden = body.hidden
        changed["hidden"] = body.hidden
    if changed:
        await accounts.audit(db, "sensor_changed", actor=admin.id, target_type="sensor",
                             target_id=sensor_index, details=changed, commit=False)
        await db.commit()
        await db.refresh(sensor)
        await sensor_list.invalidate()  # the public map shows it at once
    return _sensor_row(sensor, None)


# ================================================================== settings

CODE_MINUTES = 15
CODE_ATTEMPTS = 5


class IntervalChange(BaseModel):
    seconds: int


class RetentionChange(BaseModel):
    days: int
    code: Optional[str] = Field(None, max_length=12, description="From the email, when lowering")


def _limits(name: str) -> dict:
    default, low, high = app_settings.LIMITS[name]
    return {"default": default, "min": low, "max": high}


@router.get("/settings")
async def get_settings(admin: Admin, db: Db):
    return {
        "polling_interval_seconds": await app_settings.get_int(db, app_settings.POLLING_INTERVAL),
        "data_retention_days": await app_settings.get_int(db, app_settings.RETENTION_DAYS),
        "limits": {
            "polling_interval_seconds": _limits(app_settings.POLLING_INTERVAL),
            "data_retention_days": _limits(app_settings.RETENTION_DAYS),
        },
    }


def _in_limits(name: str, value: int) -> None:
    _, low, high = app_settings.LIMITS[name]
    if not low <= value <= high:
        _fail("out_of_range", 422)


@router.put("/settings/polling-interval")
async def set_polling_interval(body: IntervalChange, admin: Admin, db: Db):
    """How often every area is polled; used from the next poll."""
    _in_limits(app_settings.POLLING_INTERVAL, body.seconds)
    before = await app_settings.get_int(db, app_settings.POLLING_INTERVAL)
    await app_settings.set_int(db, app_settings.POLLING_INTERVAL, body.seconds)
    await accounts.audit(db, "setting_changed", actor=admin.id, target_type="setting",
                         target_id=app_settings.POLLING_INTERVAL,
                         details={"from": before, "to": body.seconds}, commit=False)
    await db.commit()
    return await get_settings(admin, db)


def _code_hash(user_id: UUID, days: int, code: str) -> str:
    message = f"{user_id}:retention:{days}:{code}".encode()
    return hmac.new(settings.secret_key.encode(), message, hashlib.sha256).hexdigest()


@router.post("/settings/retention")
async def set_retention(body: RetentionChange, admin: Admin, db: Db, response: Response):
    """
    How many days of readings to keep. Raising it applies at once. Lowering
    it deletes older readings at the next nightly cleanup, so it needs a
    code: the first call emails one (202), the second, with the code, applies.
    """
    _in_limits(app_settings.RETENTION_DAYS, body.days)
    current = await app_settings.get_int(db, app_settings.RETENTION_DAYS)
    if body.days < current:
        if not body.code:
            code = f"{secrets.randbelow(10**6):06d}"
            now = now_utc()
            await db.execute(update(OneTimeCode).where(
                OneTimeCode.user_id == admin.id, OneTimeCode.purpose == "admin_action",
                OneTimeCode.used_at.is_(None)).values(used_at=now))
            db.add(OneTimeCode(user_id=admin.id, purpose="admin_action",
                               code_hash=_code_hash(admin.id, body.days, code),
                               created_at=now, expires_at=now + timedelta(minutes=CODE_MINUTES)))
            await db.commit()
            subject, text_body = mailer.admin_code(
                admin.full_name, code, f"שינוי שמירת הנתונים ל-{body.days} ימים",
                f"keep readings for {body.days} days", CODE_MINUTES)
            try:
                await mailer.send(admin.email, subject, text_body)
            except mailer.EmailError:
                _fail("email_failed", 502)
            response.status_code = status.HTTP_202_ACCEPTED
            return {"code_sent": True, "minutes": CODE_MINUTES}
        row = (await db.execute(select(OneTimeCode).where(
            OneTimeCode.user_id == admin.id, OneTimeCode.purpose == "admin_action",
            OneTimeCode.used_at.is_(None)).order_by(OneTimeCode.created_at.desc()).limit(1)
        )).scalar_one_or_none()
        if row is None or not row.is_usable:
            _fail("code_invalid")
        if not hmac.compare_digest(row.code_hash, _code_hash(admin.id, body.days, body.code.strip())):
            row.attempts += 1
            if row.attempts >= CODE_ATTEMPTS:
                row.used_at = now_utc()
            await db.commit()
            _fail("code_invalid")
        row.used_at = now_utc()
    if body.days != current:
        await app_settings.set_int(db, app_settings.RETENTION_DAYS, body.days)
        await accounts.audit(db, "setting_changed", actor=admin.id, target_type="setting",
                             target_id=app_settings.RETENTION_DAYS,
                             details={"from": current, "to": body.days}, commit=False)
    await db.commit()
    return await get_settings(admin, db)


# ============================================================ system status

POLLER_LATE = timedelta(minutes=3)


async def _redis_bytes() -> Optional[int]:
    try:
        client = await cache._get_client()
        if client is None:
            return None
        return int((await client.info("memory")).get("used_memory"))
    except Exception:
        return None


@router.get("/status")
async def system_status(
    admin: Admin,
    db: Db,
    points: bool = Query(True, description="Ask PurpleAir for the remaining points"),
):
    """Is the poller running, how did recent polls go, how big is the data."""
    now = now_utc()
    beat = await db.get(SystemHeartbeat, "poll_tick")
    runs = (await db.execute(
        select(PollRun, PollingBox.name).join(PollingBox, PollingBox.id == PollRun.box_id)
        .order_by(PollRun.started_at.desc()).limit(20)
    )).all()
    failures = (await db.execute(select(func.count()).select_from(PollRun).where(
        PollRun.status == "error", PollRun.started_at >= now - timedelta(hours=24)
    ))).scalar_one()
    db_bytes = (await db.execute(text("SELECT pg_database_size(current_database())"))).scalar_one()
    readings = (await db.execute(text(
        "SELECT greatest(reltuples, 0)::bigint FROM pg_class WHERE relname = 'readings'"
    ))).scalar_one_or_none()
    boxes = (await db.execute(select(PollingBox).order_by(PollingBox.sort_order, PollingBox.name))).scalars().all()
    key = await purpleair_keys.active_key(db)
    return {
        "poller": {
            "last_beat": _iso(beat.last_beat if beat else None),
            "running": bool(beat and now - beat.last_beat < POLLER_LATE),
        },
        "failures_24h": failures,
        "recent_polls": [
            {"area": name, "started_at": r.started_at.isoformat(), "status": r.status,
             "sensors": r.sensors_fetched, "inserted": r.readings_inserted,
             "duration_ms": r.duration_ms, "error": r.error}
            for r, name in runs
        ],
        "areas": [await _area_row(db, b) for b in boxes],
        "database_bytes": db_bytes,
        "readings_estimate": readings,
        "sensors": (await db.execute(select(func.count()).select_from(Sensor))).scalar_one(),
        "redis_bytes": await _redis_bytes(),
        "purpleair_key": {"source": key.source, "hint": key.hint, "label": key.label},
        "remaining_points": await purpleair_keys.remaining_points(key.key) if (points and key.key) else None,
    }


# ============================================================= activity log

@router.get("/audit")
async def audit_log(
    admin: Admin,
    db: Db,
    action: Optional[str] = Query(None, max_length=64),
    actor: Optional[UUID] = Query(None),
    before: Optional[int] = Query(None, description="Entries older than this id (from next_before)"),
    limit: int = Query(50, ge=1, le=200),
):
    """The activity log, newest first, filtered by action and/or who did it."""
    stmt = (select(AuditLog, User.email, User.full_name)
            .outerjoin(User, User.id == AuditLog.actor_user_id)
            .order_by(AuditLog.id.desc()).limit(limit + 1))
    if action:
        stmt = stmt.where(AuditLog.action == action)
    if actor:
        stmt = stmt.where(AuditLog.actor_user_id == actor)
    if before:
        stmt = stmt.where(AuditLog.id < before)
    rows = (await db.execute(stmt)).all()
    more = len(rows) > limit
    rows = rows[:limit]
    actions = (await db.execute(select(AuditLog.action).distinct().order_by(AuditLog.action))).scalars().all()
    return {
        "entries": [
            {"id": e.id, "at": e.created_at.isoformat(), "action": e.action,
             "actor": {"id": e.actor_user_id, "email": email, "name": name} if e.actor_user_id else None,
             "target_type": e.target_type, "target_id": e.target_id, "details": e.details}
            for e, email, name in rows
        ],
        "next_before": rows[-1][0].id if more and rows else None,
        "actions": actions,
    }
