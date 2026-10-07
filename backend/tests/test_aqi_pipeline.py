"""
AQI / parsing regression tests.

The expected AQI values below were verified live against map.purpleair.com
("US EPA PM2.5 (AQI) 10-minute" layer) on 2026-09-16: the site's AQI matches
EPA breakpoints applied to RAW atm PM2.5, not the Barkjohn-corrected value.
"""

import uuid

import pytest

from app.services.aqi import AQIAlgorithm, apply_epa_correction, calculate_aqi
from app.workers.purpleair_poller import PurpleAirPoller


@pytest.fixture
def poller():
    # Construction only builds an httpx client; no network until used.
    return PurpleAirPoller()


@pytest.mark.parametrize(
    "pm25, expected_aqi, category",
    [
        (0.0, 0, "Good"),
        (9.0, 50, "Good"),
        (9.1, 51, "Moderate"),
        (12.8, 58, "Moderate"),  # live: Nahal Sorek 34 showed 58
        (13.9, 60, "Moderate"),  # live: lachish 857 showed 60
        (35.4, 100, "Moderate"),
        (35.5, 101, "Unhealthy for Sensitive Groups"),
    ],
)
def test_epa_breakpoints(pm25, expected_aqi, category):
    aqi, cat = calculate_aqi(pm25, AQIAlgorithm.US_EPA)
    assert aqi == expected_aqi
    assert cat.value == category


def test_aqi_uses_raw_pm25_not_corrected(poller):
    aqi, category, color, corrected = poller._compute_aqi(12.8, 12.8, 56)
    assert aqi == 58  # raw 12.8 -> 58, matches the live site
    assert category == "Moderate"
    # The Barkjohn value is still computed for diagnostics but must not drive AQI.
    assert corrected == pytest.approx(7.63, abs=0.01)
    assert calculate_aqi(corrected, AQIAlgorithm.US_EPA)[0] != aqi


def test_epa_correction_needs_cf1_and_humidity():
    assert apply_epa_correction(None, 50) is None
    assert apply_epa_correction(10.0, None) is None
    assert apply_epa_correction(10.2, 47) == pytest.approx(7.04, abs=0.01)


def _member(**overrides):
    member = {
        "sensor_index": 307420,
        "name": "Nahal Sorek 34",
        "pm2.5_atm_a": 13.45, "pm2.5_atm_b": 12.19, "pm2.5_atm": 12.8,
        "pm2.5_cf_1_a": 13.45, "pm2.5_cf_1_b": 12.19, "pm2.5_cf_1": 12.8,
        "pm10.0_atm_a": 15.0, "pm10.0_atm_b": 14.0, "pm10.0_atm": 14.5,
        "temperature_a": 84, "temperature_b": 84, "temperature": 84,
        "humidity_a": 56, "humidity_b": 56, "humidity": 56,
        "confidence": 100,
    }
    member.update(overrides)
    return member


def test_parse_member(poller):
    reading = poller._parse_purpleair_response(_member(), uuid.uuid4())
    assert reading.pm2_5 == 12.8
    assert reading.pm2_5_cf_1 == 12.8
    assert reading.aqi_value == 58
    assert reading.temperature_c == pytest.approx((84 - 32) * 5 / 9)
    assert reading.channel_a_status == "healthy"
    assert reading.health_status == "ok"


def test_parse_member_with_broken_channel_b(poller):
    # Real case: Modiin - Migdal Oz-2 reports ~3300 µg/m³ on channel B.
    reading = poller._parse_purpleair_response(
        _member(**{"pm2.5_atm_b": 3328.6, "pm2.5_atm": None, "confidence": 0}),
        uuid.uuid4(),
    )
    assert reading.channel_b_status == "error"
    # Average falls back to the healthy channel only.
    assert reading.pm2_5 == 13.45
    assert reading.health_status == "degraded"
