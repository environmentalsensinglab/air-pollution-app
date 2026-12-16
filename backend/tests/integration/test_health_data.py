"""/api/v1/health/data: 503 as soon as data collection stops (uptime monitor, deploy check)."""

from datetime import timedelta

import pytest
from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert

from app.core.time import now_utc
from app.models.polling import PollingBox, SystemHeartbeat

pytestmark = pytest.mark.integration

URL = "/api/v1/health/data"


async def _beat(db, when):
    stmt = pg_insert(SystemHeartbeat).values(name="poll_tick", last_beat=when)
    await db.execute(stmt.on_conflict_do_update(index_elements=["name"], set_={"last_beat": when}))
    await db.commit()


@pytest.fixture
async def boxes(db):
    """At least one area; every area's poll state is put back after the test."""
    rows = (await db.execute(select(PollingBox.id, PollingBox.is_active, PollingBox.last_success_at))).all()
    added = None
    if not rows:
        added = PollingBox(name="Health test area", north=31.9, south=31.8, east=35.0, west=34.9,
                           is_active=True, sort_order=99)
        db.add(added)
        await db.commit()
    yield
    if added is not None:
        await db.delete(added)
    for box_id, active, last in rows:
        await db.execute(update(PollingBox).where(PollingBox.id == box_id)
                         .values(is_active=active, last_success_at=last))
    await db.commit()


async def _set_boxes(db, **values):
    await db.execute(update(PollingBox).values(**values))
    await db.commit()


async def test_ok_while_data_arrives(client, db, boxes):
    now = now_utc()
    await _beat(db, now - timedelta(seconds=30))
    await _set_boxes(db, is_active=True, last_success_at=now - timedelta(minutes=4))
    r = await client.get(URL)
    assert r.status_code == 200
    body = r.json()
    assert body["ok"] and body["database"] and body["poller"] and body["data"]
    assert r.headers["cache-control"] == "no-store"


async def test_503_when_the_poller_stops(client, db, boxes):
    now = now_utc()
    await _beat(db, now - timedelta(minutes=10))
    await _set_boxes(db, is_active=True, last_success_at=now - timedelta(minutes=4))
    r = await client.get(URL)
    assert r.status_code == 503
    assert r.json()["poller"] is False


async def test_503_when_polls_keep_failing(client, db, boxes):
    # The poller runs, but no area has had a successful poll for 3 intervals
    # (for example the PurpleAir key ran out of points).
    now = now_utc()
    await _beat(db, now)
    await _set_boxes(db, is_active=True, last_success_at=now - timedelta(minutes=30))
    r = await client.get(URL)
    assert r.status_code == 503
    body = r.json()
    assert body["poller"] is True and body["data"] is False
    # It says what failed, never why.
    assert set(body) == {"ok", "database", "poller", "data", "last_data_at"}


async def test_no_active_areas_is_not_a_failure(client, db, boxes):
    await _beat(db, now_utc())
    await _set_boxes(db, is_active=False)
    r = await client.get(URL)
    assert r.status_code == 200
    assert r.json()["data"] is None
