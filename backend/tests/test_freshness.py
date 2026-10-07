"""A sensor that stops reporting must not keep showing its last value as current."""

import uuid
from datetime import datetime, timedelta, timezone

from app.models.reading import Reading
from app.repositories.reading import STALE_AFTER, serialize_reading
from app.services.sensor_health import assess_sensor_health


def _reading(age: timedelta) -> Reading:
    return Reading(
        id=uuid.uuid4(),
        sensor_id=uuid.uuid4(),
        timestamp=datetime.now(timezone.utc) - age,
        pm2_5=10.0,
        health_status="ok",
        health_reason=None,
    )


def test_fresh_reading_keeps_its_health():
    out = serialize_reading(_reading(timedelta(minutes=2)))
    assert out["health_status"] == "ok"
    assert out["health_reason"] is None


def test_old_reading_is_marked_stale():
    out = serialize_reading(_reading(STALE_AFTER + timedelta(minutes=5)))
    assert out["health_status"] == "stale"
    assert "No update for" in out["health_reason"]


def test_sensor_health_states():
    now = datetime.now(timezone.utc)
    kwargs = dict(channel_disagreement=False, polling_interval_seconds=300, now=now)
    assert assess_sensor_health(
        channel_a_status="missing", channel_b_status="missing",
        confidence=100, last_seen=int(now.timestamp()), **kwargs,
    )[0] == "offline"
    assert assess_sensor_health(
        channel_a_status="healthy", channel_b_status="healthy",
        confidence=100, last_seen=int(now.timestamp()) - 3600, **kwargs,
    )[0] == "stale"
    assert assess_sensor_health(
        channel_a_status="healthy", channel_b_status="healthy",
        confidence=20, last_seen=int(now.timestamp()), **kwargs,
    )[0] == "degraded"
    assert assess_sensor_health(
        channel_a_status="healthy", channel_b_status="healthy",
        confidence=100, last_seen=int(now.timestamp()), **kwargs,
    ) == ("ok", None)
