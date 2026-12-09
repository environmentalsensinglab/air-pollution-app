"""
Phase 1 (data accuracy) tests: PurpleAir-parity AQI, 10-minute field, last_seen
stamping, unreliable-sensor rules and serving-time behaviour.
"""

import uuid
from datetime import datetime, timedelta, timezone

import pytest

from app.models.reading import Reading
from app.repositories.reading import STALE_AFTER, serialize_reading
from app.services.aqi import calculate_aqi_epa
from app.services.sensor_health import assess_sensor_health
from app.workers.purpleair_poller import PurpleAirPoller

NOW = datetime(2026, 10, 7, 12, 0, tzinfo=timezone.utc)


@pytest.mark.parametrize(
    "pm25, aqi, category",
    [
        (5.1, 28, "Good"),             # Har Hazon 556, atm
        (8.6, 48, "Good"),             # Har Hazon 556, 10-minute
        (9.0, 50, "Good"),
        (9.05, 51, "Moderate"),        # rounds to 9.1
        (9.1, 51, "Moderate"),
        (35.4, 100, "Moderate"),
        (35.45, 101, "Unhealthy for Sensitive Groups"),
        (55.4, 150, "Unhealthy for Sensitive Groups"),
        (125.4, 200, "Unhealthy"),
        (225.4, 300, "Very Unhealthy"),
        (225.5, 301, "Hazardous"),
        (325.4, 500, "Hazardous"),
        (900.0, 500, "Hazardous"),
    ],
)
def test_aqi_golden_vectors(pm25, aqi, category):
    value, cat = calculate_aqi_epa(pm25)
    assert value == aqi
    assert cat.value == category


def _member(**overrides):
    member = {
        "sensor_index": 1,
        "pm2.5_atm_a": 5.0, "pm2.5_atm_b": 5.2, "pm2.5_atm": 5.1,
        "pm2.5_10minute": 8.6,
        "pm2.5_cf_1_a": 5.0, "pm2.5_cf_1_b": 5.2, "pm2.5_cf_1": 5.1,
        "temperature_a": 90.0, "temperature_b": 90.0, "temperature": 90.0,
        "humidity_a": 40, "humidity_b": 40, "humidity": 40,
        "0.3_um_count": 800.0, "0.3_um_count_a": 800.0, "0.3_um_count_b": 800.0,
        "confidence": 100, "channel_flags": 0,
        "rssi": -60, "uptime": 1234,
        "last_seen": int(NOW.timestamp()),
    }
    member.update(overrides)
    return member


@pytest.fixture
def poller():
    return PurpleAirPoller()


def test_headline_aqi_is_realtime_and_10minute_is_stored_beside_it(poller):
    reading = poller._parse_purpleair_response(_member(), uuid.uuid4())
    assert reading.pm2_5_10min == 8.6
    assert reading.pm2_5 == 5.1
    assert reading.aqi_value == 28  # real-time 5.1; the 10-minute AQI (48) is derived when serving


def test_falls_back_to_10minute_when_realtime_missing(poller):
    reading = poller._parse_purpleair_response(
        _member(**{"pm2.5_atm": None, "pm2.5_atm_a": None, "pm2.5_atm_b": None}), uuid.uuid4())
    assert reading.aqi_value == 48


def test_reading_is_stamped_with_last_seen_and_diagnostics(poller):
    reading = poller._parse_purpleair_response(_member(), uuid.uuid4())
    assert reading.timestamp == NOW
    assert (reading.channel_flags, reading.rssi, reading.uptime) == (0, -60, 1234)
    assert reading.ingest_version == 2
    assert reading.pm0_3_um_count == 800.0  # PurpleAir's combined count field


def _health(**kw):
    args = dict(
        channel_a_status="healthy", channel_b_status="healthy",
        channel_disagreement=False, confidence=100, last_seen=int(NOW.timestamp()),
        polling_interval_seconds=300, channel_flags=0, now=NOW,
    )
    args.update(kw)
    return assess_sensor_health(**args)[0]


@pytest.mark.parametrize(
    "kwargs, expected",
    [
        ({}, "ok"),
        ({"channel_flags": 3}, "unreliable"),                                   # U1
        ({"channel_flags": 1, "usable_pm2_5": 0.2}, "unreliable"),              # U2 near zero
        ({"channel_flags": 2, "usable_pm2_5": 9.0, "usable_count_0_3": 0}, "unreliable"),  # U2 dead laser
        ({"channel_flags": 1, "usable_pm2_5": 9.0, "usable_count_0_3": 500}, "ok"),
        ({"confidence": 10}, "unreliable"),                                     # U3
        ({"confidence": 10, "channel_flags": 1, "usable_pm2_5": 9.0}, "degraded"),  # one channel flagged + low confidence stays degraded
        ({"confidence": 50}, "degraded"),
        ({"confidence": 50, "usable_pm2_5": 0.1}, "unreliable"),               # U4: suspect and reads ~0
        ({"channel_disagreement": True, "usable_pm2_5": 0.2}, "unreliable"),   # U4
        ({"confidence": 50, "usable_pm2_5": 6.0}, "degraded"),
        ({"channel_b_status": "missing", "usable_pm2_5": 9.0}, "degraded"),
        ({"channel_a_status": "missing", "channel_b_status": "missing"}, "offline"),
        ({"last_seen": int(NOW.timestamp()) - 1800}, "stale"),
        # precedence: offline > unreliable > stale
        ({"channel_flags": 3, "last_seen": int(NOW.timestamp()) - 1800}, "unreliable"),
        ({"channel_a_status": "missing", "channel_b_status": "missing", "channel_flags": 3}, "offline"),
    ],
)
def test_health_rules(kwargs, expected):
    assert _health(**kwargs) == expected


def _reading(age_minutes, health="ok"):
    return Reading(
        id=uuid.uuid4(), sensor_id=uuid.uuid4(),
        timestamp=datetime.now(timezone.utc) - timedelta(minutes=age_minutes),
        pm2_5=5.1, pm2_5_10min=8.6, aqi_value=48,
        temperature_c=30.0, temperature_est_c=25.9, humidity=40.0, humidity_est=65.0,
        health_status=health, channel_disagreement=False,
    )


def test_serialize_headline_is_realtime_with_10minute_beside_it():
    data = serialize_reading(_reading(1), full=True)
    assert data["pm2_5"] == 5.1 and data["pm2_5_10min"] == 8.6
    assert data["aqi_value"] == 48 and data["aqi_10min"] == 48
    assert data["temperature_c"] == 25.9 and data["temperature_c_raw"] == 30.0
    assert data["humidity"] == 65.0 and data["humidity_raw"] == 40.0


def test_stale_threshold_is_at_least_15_minutes():
    assert STALE_AFTER >= timedelta(minutes=15)
    assert serialize_reading(_reading(10))["health_status"] == "ok"
    assert serialize_reading(_reading(30))["health_status"] == "stale"


def test_stale_does_not_hide_unreliable_or_offline():
    assert serialize_reading(_reading(30, "unreliable"))["health_status"] == "unreliable"
    assert serialize_reading(_reading(30, "offline"))["health_status"] == "offline"


def test_channel_disagreement_threshold_is_40_percent(poller):
    # 5.4 vs 3.0 is 57% apart (flagged); 5.0 vs 3.5 is 35% apart (not flagged).
    assert poller._parse_purpleair_response(
        _member(**{"pm2.5_atm_a": 5.4, "pm2.5_atm_b": 3.0}), uuid.uuid4()).channel_disagreement
    assert not poller._parse_purpleair_response(
        _member(**{"pm2.5_atm_a": 5.0, "pm2.5_atm_b": 3.5}), uuid.uuid4()).channel_disagreement


def _row(**kw):
    base = dict(
        id=uuid.uuid4(), sensor_id=uuid.uuid4(),
        timestamp=datetime.now(timezone.utc) - timedelta(minutes=1),
        pm2_5=5.0, pm2_5_10min=5.0, aqi_value=28,
        channel_a_status="healthy", channel_b_status="healthy",
        channel_disagreement=False, confidence=100.0, channel_flags=0,
        health_status="ok",
    )
    base.update(kw)
    return Reading(**base)


def test_serialize_gives_translatable_reason_codes():
    r = _row(health_status="degraded", health_reason="Channels A/B disagree (57%)",
             channel_disagreement=True, channel_disagreement_percent=57.1, confidence=60.0)
    data = serialize_reading(r)
    assert {"code": "channels_disagree", "percent": 57} in data["health_reasons"]
    assert {"code": "low_confidence", "confidence": 60} in data["health_reasons"]
    assert data["health_reason"] == "Channels A/B disagree (57%)"  # English text kept


def test_stale_reason_is_a_code_with_minutes():
    data = serialize_reading(_row(timestamp=datetime.now(timezone.utc) - timedelta(minutes=40)))
    assert data["health_status"] == "stale"
    assert data["health_reasons"] == [{"code": "stale", "minutes": 40}]


def test_unreliable_codes():
    both = serialize_reading(_row(health_status="unreliable", health_reason="x", channel_flags=3))
    assert both["health_reasons"] == [{"code": "both_flagged"}]
    zero = serialize_reading(_row(
        health_status="unreliable", health_reason="x", channel_flags=1,
        pm2_5_atm_b=0.1, pm2_5=0.1))
    assert zero["health_reasons"] == [{"code": "remaining_near_zero"}]


def test_ok_has_no_reasons_and_unknown_history_falls_back_to_text():
    assert serialize_reading(_row())["health_reasons"] == []
    odd = serialize_reading(_row(health_status="degraded", health_reason="Legacy reason"))
    assert odd["health_reasons"] == [{"code": "text", "text": "Legacy reason"}]
