"""The SQL that only PostgreSQL can check: time buckets, latest readings, visibility, migrations."""

import uuid
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

import pytest
from sqlalchemy import text

from app.models.polling import PollingBox
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.repositories.reading import ReadingRepository
from app.repositories.sensor import SensorRepository
from app.services.maintenance import purge_account_data

from .conftest import alembic

pytestmark = pytest.mark.integration

TZ = "Asia/Jerusalem"


async def make_sensor(db, index, lat=31.25, lon=34.79, hidden=False):
    sensor = Sensor(provider="PurpleAir", provider_sensor_id=index, name=f"s{index}",
                    lat=lat, lon=lon, is_active=True, is_hidden=hidden)
    db.add(sensor)
    await db.flush()
    return sensor


def reading(sensor, at, pm, **extra):
    return Reading(id=uuid.uuid4(), sensor_id=sensor.id, timestamp=at, pm2_5=pm,
                   channel_disagreement=False, **extra)


async def make_box(db, active=True):
    db.add(PollingBox(name=f"box {uuid.uuid4().hex[:6]}", north=31.4, south=31.1,
                      east=35.0, west=34.6, is_active=active))
    await db.flush()


async def test_hourly_buckets_average_and_skip_unusable_samples(db):
    sensor = await make_sensor(db, 1)
    start = datetime(2026, 3, 1, 10, 0, tzinfo=timezone.utc)
    db.add_all([
        reading(sensor, start + timedelta(minutes=2), 10.0),
        reading(sensor, start + timedelta(minutes=32), 20.0),
        reading(sensor, start + timedelta(minutes=40), 999.0, health_status="offline"),
        reading(sensor, start + timedelta(minutes=62), 40.0),
    ])
    await db.commit()

    rows = await ReadingRepository(db).aggregate_for_sensors(
        [sensor.id], start, start + timedelta(hours=2), "1h", TZ)
    assert [(r.bucket_start, round(r[2], 3), r[-1]) for r in rows] == [
        (start, 15.0, 2),
        (start + timedelta(hours=1), 40.0, 1),
    ]


async def test_daily_buckets_follow_local_midnight_across_daylight_saving(db):
    sensor = await make_sensor(db, 2)
    tz = ZoneInfo(TZ)
    # Israel moves to summer time on Friday 27 March 2026 at 02:00.
    days = [datetime(2026, 3, d, 12, 0, tzinfo=tz) for d in (26, 27, 28)]
    db.add_all([reading(sensor, d.astimezone(timezone.utc), float(i)) for i, d in enumerate(days)])
    # 00:30 local on the 28th belongs to the 28th, not the 27th.
    db.add(reading(sensor, datetime(2026, 3, 28, 0, 30, tzinfo=tz).astimezone(timezone.utc), 10.0))
    await db.commit()

    rows = await ReadingRepository(db).aggregate_for_sensors(
        [sensor.id], datetime(2026, 3, 25, tzinfo=timezone.utc),
        datetime(2026, 3, 30, tzinfo=timezone.utc), "1d", TZ)
    starts = [r.bucket_start.astimezone(tz) for r in rows]
    assert [(s.day, s.hour, s.minute) for s in starts] == [(26, 0, 0), (27, 0, 0), (28, 0, 0)]
    assert [r[-1] for r in rows] == [1, 1, 2]
    assert rows[2][2] == pytest.approx(6.0)


async def test_latest_reading_per_sensor(db):
    a = await make_sensor(db, 3)
    b = await make_sensor(db, 4)
    await make_sensor(db, 5)  # no readings at all
    now = datetime(2026, 5, 1, 12, tzinfo=timezone.utc)
    db.add_all([
        reading(a, now - timedelta(minutes=20), 1.0),
        reading(a, now - timedelta(minutes=10), 2.0),
        reading(b, now - timedelta(hours=3), 3.0),
    ])
    await db.commit()

    repo = ReadingRepository(db)
    every = {r.sensor_id: r.pm2_5 for r in await repo.get_latest_for_all_sensors()}
    assert every == {a.id: 2.0, b.id: 3.0}
    some = await repo.get_latest_for_sensors([b.id])
    assert [(r.sensor_id, r.pm2_5) for r in some] == [(b.id, 3.0)]


async def test_visible_sensors_are_unhidden_and_inside_an_active_box(db):
    inside = await make_sensor(db, 6)
    hidden = await make_sensor(db, 7, hidden=True)
    outside = await make_sensor(db, 8, lat=32.8, lon=35.0)
    repo = SensorRepository(db)

    await make_box(db, active=False)
    await db.commit()
    assert await repo.visible_ids() == set()

    await make_box(db, active=True)
    await db.commit()
    visible = await repo.visible_ids()
    assert inside.id in visible
    assert hidden.id not in visible and outside.id not in visible


async def test_maintenance_purges_only_old_account_rows(db):
    from app.core.security import hash_password
    from app.core.time import now_utc
    from app.models.user import AuditLog, OneTimeCode, User, UserSession

    now = now_utc()
    user = User(email="old@example.org", hashed_password=hash_password("whatever123"),
                full_name="Old", role="researcher", is_active=True, created_at=now,
                failed_login_attempts=0)
    db.add(user)
    await db.flush()
    db.add_all([
        UserSession(user_id=user.id, jwt_token_id="old", created_at=now - timedelta(days=60),
                    expires_at=now - timedelta(days=40), is_active=False),
        UserSession(user_id=user.id, jwt_token_id="new", created_at=now,
                    expires_at=now + timedelta(hours=12), is_active=True),
        OneTimeCode(user_id=user.id, purpose="invite", code_hash="a" * 64,
                    created_at=now - timedelta(days=20), expires_at=now - timedelta(days=10)),
        OneTimeCode(user_id=user.id, purpose="invite", code_hash="b" * 64,
                    created_at=now, expires_at=now + timedelta(days=1)),
        AuditLog(created_at=now - timedelta(days=400), action="login"),
        AuditLog(created_at=now, action="login"),
    ])
    await db.commit()

    await purge_account_data(db)

    counts = {}
    for table in ("user_sessions", "one_time_codes", "audit_log"):
        counts[table] = (await db.execute(text(f"SELECT count(*) FROM {table}"))).scalar()
    assert counts == {"user_sessions": 1, "one_time_codes": 1, "audit_log": 1}


def test_accounts_migration_downgrades_and_upgrades_again(migrated_database):
    alembic("downgrade", "e5f6a7b8c9d0")
    alembic("upgrade", "head")
    assert "(head)" in alembic("current").stdout


def test_purpleair_keys_migration_downgrades_and_upgrades_again(migrated_database):
    alembic("downgrade", "f6a7b8c9d0e1")
    alembic("upgrade", "head")
    assert "(head)" in alembic("current").stdout


def test_covering_index_migration_downgrades_and_upgrades_again(migrated_database):
    alembic("downgrade", "a7b8c9d0e1f2")
    alembic("upgrade", "head")
    assert "b8c9d0e1f2a3 (head)" in alembic("current").stdout
