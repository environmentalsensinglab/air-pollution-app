"""The researcher download script and the field catalog (no database or network)."""

import csv
import io
import json
from datetime import datetime, timedelta, timezone

import pytest

from app.services import research_script
from app.services.aqi import apply_epa_correction, calculate_aqi_epa
from app.services.research_fields import BY_NAME, DEFAULT_FIELDS, FIELDS, RESEARCH_BUCKETS, resolve
from app.services.scripts import download_air_quality as script

UTC = timezone.utc


def t(day, hour=0, minute=0):
    return datetime(2026, 3, day, hour, minute, tzinfo=UTC)


# ----------------------------------------------------------- field catalog

def test_catalog_defaults_and_rules():
    assert [f.name for f in resolve(None, "1h")] == DEFAULT_FIELDS
    assert [f.name for f in resolve("pm2_5, pm2_5 ,aqi", "1h")] == ["pm2_5", "aqi"]
    with pytest.raises(ValueError, match="bucket=raw"):
        resolve("pm2_5,health_status", "1d")
    assert resolve("health_status", "raw")[0].name == "health_status"
    with pytest.raises(ValueError, match="Unknown"):
        resolve("pm2_5,wind", "raw")


def test_every_purpleair_mapping_has_a_known_transform():
    for f in FIELDS:
        assert f.transform in script.TRANSFORMS, f.name
        if f.transform == "epa":
            assert len(f.purpleair) == 2
        elif f.purpleair:
            assert len(f.purpleair) == 1, f.name
    assert set(RESEARCH_BUCKETS.values()) == set(script.PA_WINDOW_DAYS)


# ------------------------------------------- formulas match the server's

@pytest.mark.parametrize("pm", [0, 0.04, 5, 9.0, 9.05, 9.1, 12.34, 35.45, 55.4, 125.5, 250, 325.4, 400])
def test_script_aqi_matches_server(pm):
    assert script.aqi(pm) == calculate_aqi_epa(pm)[0]


@pytest.mark.parametrize("cf1", [0, 10, 29.9, 30, 40, 50, 100, 209, 210, 235, 260, 400])
@pytest.mark.parametrize("rh", [10, 45, 90])
def test_script_epa_correction_matches_server(cf1, rh):
    assert script.epa(cf1, rh) == pytest.approx(apply_epa_correction(cf1, rh))


def test_temperature_and_humidity_estimates_match_the_database_formulas():
    c = (86 - 32) * 5 / 9
    assert script.temp_est(86) == pytest.approx(1.0227 * c - 4.80506)
    assert script.hum_est(40) == pytest.approx(1.4498 * 40 + 7.022)
    assert script.hum_est(90) == 100.0


# ------------------------------------------------------------------ plan

HELD = {200: [(t(5), t(20, 12))], 300: [(t(1), t(31, 23, 55))]}
NOW = t(31, 23, 59)


def test_plan_uses_our_database_where_it_holds_everything():
    ours, pa = script.plan([300], {300: [(t(2), t(9, 23, 55))]}, t(2), t(10), 60, [], NOW)
    assert ours == [300] and pa == []


def test_plan_fetches_unknown_sensors_and_missing_dates_from_purpleair():
    ours, pa = script.plan([200, 999], HELD, t(1), t(31), 60, [], NOW)
    assert ours == [200]
    assert (200, t(1), t(5)) in pa                    # before our first reading
    assert (200, t(20, 13), t(31)) in pa               # sensor stopped: after the last
    assert (999, t(1), t(31)) in pa                    # not ours at all


def test_plan_fills_gaps_between_our_periods_on_whole_intervals():
    held = {5: [(t(1), t(1, 16, 55)), (t(2, 12, 3), t(2, 23, 55))]}
    ours, pa = script.plan([5], held, t(1), t(3), 60, [], NOW)
    assert ours == [5]
    # Our hours 16:00 and 12:00 are partly ours: PurpleAir fills 17:00 to 12:00.
    assert pa == [(5, t(1, 17), t(2, 12))]
    _, raw = script.plan([5], held, t(1), t(3), 0, [], NOW)
    assert raw == [(5, t(1, 16, 55, ) + timedelta(seconds=1), t(2, 12, 3))]


def test_plan_with_a_column_we_dont_store_uses_purpleair_only():
    ours, pa = script.plan([300], HELD, t(2), t(10), 60, ["voc"], NOW)
    assert ours == [] and pa == [(300, t(2), t(10))]


def test_plan_does_not_ask_purpleair_for_the_future():
    ours, pa = script.plan([300], HELD, t(30), t(31, 23, 59) + timedelta(days=5), 60, [], NOW)
    assert pa == []


# ------------------------------------------------------- PurpleAir paging

class FakeHttp:
    """Stands in for http_json/open_url: routes by URL prefix."""

    def __init__(self, routes):
        self.routes = routes
        self.calls = []

    def json(self, method, url, headers=None, body=None):
        self.calls.append((method, url, headers, body))
        for prefix, handler in self.routes.items():
            if url.startswith(prefix):
                return handler(url, body)
        raise AssertionError(f"unexpected {method} {url}")

    def open(self, method, url, headers=None, body=None, **kw):
        self.calls.append((method, url, headers, body))
        for prefix, handler in self.routes.items():
            if url.startswith(prefix):
                return io.BytesIO(handler(url, body))
        raise AssertionError(f"unexpected {method} {url}")


def _query(url):
    from urllib.parse import parse_qs, urlparse
    return {k: v[0] for k, v in parse_qs(urlparse(url).query).items()}


def history_handler(fail_long_windows=False):
    def handle(url, _):
        q = _query(url)
        start, end = int(q["start_timestamp"]), int(q["end_timestamp"])
        if fail_long_windows and end - start > 86400:
            raise script.HttpError(400, "time span too long")
        step = int(q["average"]) * 60 or 120
        fields = q["fields"].split(",")
        data = [[ts] + [10.0 + i for i, _ in enumerate(fields)] for ts in range(start, end, step)]
        return {"fields": ["time_stamp", *fields], "data": list(reversed(data))}
    return handle


def test_history_is_fetched_in_windows_oldest_first(monkeypatch):
    fake = FakeHttp({"https://api.purpleair.com/v1/sensors/7/history": history_handler()})
    monkeypatch.setattr(script, "http_json", fake.json)
    rows = list(script.PurpleAir("KEY").history(7, t(1), t(1) + timedelta(days=30), 60, ["pm2.5_atm"]))
    assert len(fake.calls) == 3  # 14-day windows for hourly averages
    assert all(c[2] == {"X-API-Key": "KEY"} for c in fake.calls)
    stamps = [r["time_stamp"] for r in rows]
    assert stamps == sorted(stamps) and len(stamps) == 30 * 24


def test_history_halves_the_window_when_purpleair_refuses_it(monkeypatch):
    fake = FakeHttp({"https://api.purpleair.com/v1/sensors/7/history": history_handler(True)})
    monkeypatch.setattr(script, "http_json", fake.json)
    rows = list(script.PurpleAir("KEY").history(7, t(1), t(3), 60, ["pm2.5_atm"]))
    assert len(rows) == 48


# --------------------------------------------------------------- whole run

def test_full_run_merges_both_sources(monkeypatch, tmp_path):
    config = {
        "api_url": "https://air.test/api/v1",
        "sensors": [200, 999],
        "start": "2026-03-04T00:00:00Z",
        "end": "2026-03-06T00:00:00Z",
        "bucket": "1h",
        "fields": ["pm2_5", "aqi", "temperature_est_c", "pm2_5_10min"],
        "extra_fields": [],
        "tz": "Asia/Jerusalem",
    }
    catalog = {"fields": [f.public() for f in FIELDS], "buckets": RESEARCH_BUCKETS}
    our_csv = (
        "﻿sensor_index,sensor_name,latitude,longitude,timestamp_utc,timestamp_local,"
        "pm2_5,aqi,temperature_est_c,pm2_5_10min,n,source\n"
        "200,Beta,31.2,34.8,2026-03-05T00:00:00Z,2026-03-05T02:00:00+02:00,12.0,57,20.1,11.0,12,our_database\n"
    ).encode("utf-8")
    seen_bodies = []

    def login(url, body):
        seen_bodies.append(body)
        return {"access_token": "T"}

    fake = FakeHttp({
        "https://air.test/api/v1/auth/login": login,
        "https://air.test/api/v1/auth/logout": lambda u, b: None,
        "https://air.test/api/v1/research/fields": lambda u, b: catalog,
        "https://air.test/api/v1/research/sensors": lambda u, b: [
            {"sensor_index": 200, "name": "Beta", "latitude": 31.2, "longitude": 34.8,
             "first_reading": "2026-03-05T00:00:00Z", "last_reading": "2026-03-20T00:00:00Z"},
        ],
        "https://air.test/api/v1/research/export": lambda u, b: our_csv,
        "https://air.test/api/v1/research/coverage": lambda u, b: {
            "gap_minutes": 30,
            "sensors": {"200": [["2026-03-05T00:00:00+00:00", "2026-03-20T00:00:00+00:00"]]}},
        "https://api.purpleair.com/v1/sensors/999/history": history_handler(),
        "https://api.purpleair.com/v1/sensors/200/history": history_handler(),
        "https://api.purpleair.com/v1/sensors/999": lambda u, b: {
            "sensor": {"name": "Far away", "latitude": 32.0, "longitude": 35.0}},
    })
    monkeypatch.setattr(script, "http_json", fake.json)
    monkeypatch.setattr(script, "open_url", fake.open)
    monkeypatch.setattr("builtins.input", lambda prompt: "r@example.org")
    passwords = iter(["login password", "PA-KEY"])
    monkeypatch.setattr(script.getpass, "getpass", lambda prompt: next(passwords))
    monkeypatch.delenv("PURPLEAIR_API_KEY", raising=False)

    out = tmp_path / "out.csv"
    assert script.main(["--out", str(out)], config=config, now=datetime(2026, 4, 1, tzinfo=UTC)) == 0

    text = out.read_text(encoding="utf-8-sig")
    rows = list(csv.DictReader(io.StringIO("\n".join(l for l in text.splitlines() if not l.startswith("#")))))
    ours = [r for r in rows if r["source"] == "our_database"]
    theirs = [r for r in rows if r["source"] == "purpleair"]
    assert len(ours) == 1 and ours[0]["n"] == "12"
    # Sensor 200 before our first reading (24 h) and sensor 999 for both days (48 h).
    assert sum(r["sensor_index"] == "200" for r in theirs) == 24
    assert sum(r["sensor_index"] == "999" for r in theirs) == 48
    far = next(r for r in theirs if r["sensor_index"] == "999")
    assert far["sensor_name"] == "Far away"
    assert far["timestamp_local"].endswith("+02:00")
    # Fake PurpleAir answers 10.0 for pm2.5_atm and 11.0 for temperature (°F).
    assert far["pm2_5"] == "10.0" and far["aqi"] == str(script.aqi(10.0))
    assert float(far["temperature_est_c"]) == pytest.approx(script.temp_est(11.0), abs=1e-3)
    assert far["pm2_5_10min"] == ""  # exists only in our database
    # The PurpleAir key went only to PurpleAir; our server saw only the login.
    for method, url, headers, body in fake.calls:
        sent = json.dumps([headers, body])
        assert ("PA-KEY" in sent) == url.startswith("https://api.purpleair.com")
    assert seen_bodies == [{"email": "r@example.org", "password": "login password"}]


def test_rendered_script_carries_the_selection():
    text = research_script.render(
        api_url="https://air.example.org/api/v1", sensors=[1, 2],
        start=datetime(2026, 1, 1, tzinfo=UTC), end=datetime(2026, 2, 1, tzinfo=UTC),
        bucket="1d", fields=["pm2_5"], extra_fields=[], tz="Asia/Jerusalem",
    )
    namespace: dict = {}
    exec(compile(text, "download_air_quality.py", "exec"), namespace)
    assert namespace["CONFIG"]["sensors"] == [1, 2]
    assert namespace["CONFIG"]["start"] == "2026-01-01T00:00:00Z"
    assert BY_NAME["pm2_5"].purpleair == ("pm2.5_atm",)
