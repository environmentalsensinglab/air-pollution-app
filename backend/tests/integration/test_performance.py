"""The speed work: one-transaction polls, the cached sensor list, 304s, the covering index."""

import json
from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import event, func, select, text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.models.polling import PollingBox
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.services import sensor_list
from app.workers import purpleair_poller
from app.workers.purpleair_poller import PurpleAirPoller

pytestmark = pytest.mark.integration

# Recent, so the public list (which hides sensors silent for a day) shows them.
SEEN = (datetime.now(timezone.utc) - timedelta(minutes=3)).replace(microsecond=0)


class MemoryCache:
    """Stands in for Redis."""

    def __init__(self):
        self.data = {}
        self.ttl = {}

    async def get(self, key):
        return self.data.get(key)

    async def set(self, key, value, ttl=None):
        self.data[key] = value
        self.ttl[key] = ttl
        return True

    async def delete(self, key):
        return self.data.pop(key, None) is not None


@pytest.fixture
def memory_cache(monkeypatch):
    fake = MemoryCache()
    monkeypatch.setattr(sensor_list, "cache", fake)
    return fake


def member(index, name, lat=31.25, lon=34.79, seen=SEEN):
    return {
        "sensor_index": index, "name": name, "latitude": lat, "longitude": lon,
        "pm2.5_atm_a": 5.0, "pm2.5_atm_b": 5.2, "pm2.5_atm": 5.1, "pm2.5_10minute": 6.0,
        "pm2.5_cf_1_a": 5.0, "pm2.5_cf_1_b": 5.2, "pm2.5_cf_1": 5.1,
        "temperature_a": 80.0, "temperature_b": 80.0, "temperature": 80.0,
        "humidity_a": 40, "humidity_b": 40, "humidity": 40,
        "confidence": 100, "channel_flags": 0, "last_seen": int(seen.timestamp()),
    }


async def test_a_poll_is_one_transaction_and_refreshes_the_public_list(engine, db, memory_cache, monkeypatch):
    monkeypatch.setattr(purpleair_poller, "AsyncSessionLocal",
                        async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False))
    db.add(PollingBox(name="area", north=31.4, south=31.1, east=35.0, west=34.6, is_active=True))
    db.add(Sensor(provider="PurpleAir", provider_sensor_id=1, name="old name", lat=31.25, lon=34.79,
                  is_active=True, is_hidden=False))
    await db.commit()

    statements = []
    listener = lambda *args: statements.append(args[2])  # noqa: E731
    event.listen(engine.sync_engine, "before_cursor_execute", listener)
    try:
        result = {"inserted": 0, "duplicates": 0, "failed": 0, "errors": []}
        members = [member(1, "new name"), member(2, "brand new"), member(3, "elsewhere", lat=32.9)]
        await PurpleAirPoller()._store_members(members, result)
    finally:
        event.remove(engine.sync_engine, "before_cursor_execute", listener)

    assert result["inserted"] == 3 and result["failed"] == 0
    # Before: about four statements per sensor. Now: load, two new sensors,
    # one update, one insert, and the list rebuild (sensors, boxes, latest).
    assert len(statements) <= 10, statements

    names = dict((await db.execute(select(Sensor.provider_sensor_id, Sensor.name))).all())
    assert names == {1: "new name", 2: "brand new", 3: "elsewhere"}
    assert (await db.execute(select(func.count()).select_from(Reading))).scalar_one() == 3

    # The list was rebuilt in the cache: only the sensors inside the area.
    listed = json.loads(memory_cache.data["sensors:list:v3"])
    assert memory_cache.ttl["sensors:list:v3"] == sensor_list.POLLER_TTL_SECONDS
    assert sorted(s["name"] for s in listed) == ["brand new", "new name"]

    # The same poll again stores nothing new.
    again = {"inserted": 0, "duplicates": 0, "failed": 0, "errors": []}
    await PurpleAirPoller()._store_members(members, again)
    assert again["inserted"] == 0 and again["duplicates"] == 3


async def test_the_lists_answer_304_until_they_change(client, db, memory_cache):
    db.add(PollingBox(name="area", north=31.4, south=31.1, east=35.0, west=34.6, is_active=True))
    await db.commit()

    for path in ("/api/v1/sensors/with-readings", "/api/v1/boxes/"):
        first = await client.get(path)
        assert first.status_code == 200
        tag = first.headers["etag"]
        same = await client.get(path, headers={"If-None-Match": tag})
        assert same.status_code == 304 and same.content == b""

    # Renaming the area changes the boxes list, so its ETag changes too.
    tag = (await client.get("/api/v1/boxes/")).headers["etag"]
    await db.execute(text("UPDATE polling_boxes SET name = 'renamed'"))
    await db.commit()
    changed = await client.get("/api/v1/boxes/", headers={"If-None-Match": tag})
    assert changed.status_code == 200 and changed.json()[0]["name"] == "renamed"


async def test_the_sensor_list_is_served_from_the_cache_between_polls(client, db, memory_cache):
    db.add(PollingBox(name="area", north=31.4, south=31.1, east=35.0, west=34.6, is_active=True))
    await db.commit()
    await client.get("/api/v1/sensors/with-readings")
    assert "sensors:list:v3" in memory_cache.data
    # Built for a visitor: short-lived, so it can't hide a poll for long.
    assert memory_cache.ttl["sensors:list:v3"] == sensor_list.VISITOR_TTL_SECONDS
    memory_cache.data["sensors:list:v3"] = '[{"from": "cache"}]'
    assert (await client.get("/api/v1/sensors/with-readings")).json() == [{"from": "cache"}]
    await sensor_list.invalidate()
    assert (await client.get("/api/v1/sensors/with-readings")).json() == []


async def test_the_readings_index_carries_the_averaged_columns(db):
    definition = (await db.execute(text(
        "SELECT indexdef FROM pg_indexes WHERE indexname = 'uq_readings_sensor_timestamp'"
    ))).scalar_one()
    assert "UNIQUE" in definition
    for column in ('"pm2.5"', '"pm10.0"', '"pm1.0"', "temperature_est_c", "humidity_est",
                   "pressure", "health_status"):
        assert column in definition
