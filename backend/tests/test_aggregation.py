"""Averaged history: bucket rules, point caps, AQI-from-mean and the endpoint's shape."""

import uuid
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from app.dependencies import get_reading_repository, get_visible_sensor_ids
from app.main import app
from app.api.v1 import readings as readings_api
from app.services import aggregation as agg

UTC = timezone.utc
T0 = datetime(2026, 10, 7, 0, 0, tzinfo=UTC)


@pytest.mark.parametrize(
    "span, expected",
    [
        (timedelta(hours=6), "raw"),
        (timedelta(days=3), "raw"),
        (timedelta(days=3, minutes=1), "10m"),
        (timedelta(days=6), "10m"),
        (timedelta(days=7), "30m"),
        (timedelta(days=20), "30m"),
        (timedelta(days=30), "1h"),
        (timedelta(days=41), "1h"),
        (timedelta(days=42), "1d"),
        (timedelta(days=365), "1d"),
    ],
)
def test_default_bucket_by_range(span, expected):
    assert agg.default_bucket(T0, T0 + span) == expected


def test_every_default_stays_within_the_point_cap():
    for days in range(1, 366):
        end = T0 + timedelta(days=days)
        b = agg.default_bucket(T0, end)
        n = agg.expected_points(T0, end, b)
        assert n is None or n <= agg.MAX_POINTS_PER_SERIES, (days, b, n)


def test_hint_names_a_bucket_that_fits():
    end = T0 + timedelta(days=30)
    hint = agg.coarsest_fitting_hint(T0, end)
    assert agg.expected_points(T0, end, hint) <= agg.MAX_POINTS_PER_SERIES


def test_aqi_comes_from_the_mean_not_from_averaging_aqis():
    # PM 5.0 -> AQI 28 and PM 35.4 -> AQI 100; their mean PM 20.2 -> AQI 72,
    # while the mean of the two AQIs would be 64.
    assert agg.aqi_of_mean((5.0 + 35.4) / 2) == 72
    assert agg.aqi_of_mean(None) is None


class FakeRepo:
    def __init__(self, rows):
        self.rows = rows
        self.calls = []

    async def aggregate_for_sensors(self, ids, start, end, bucket, tz):
        self.calls.append((ids, start, end, bucket, tz))
        return self.rows


class MemoryCache:
    """Stands in for Redis."""

    def __init__(self):
        self.data, self.ttl = {}, {}

    async def get(self, key):
        return self.data.get(key)

    async def set(self, key, value, ttl=None):
        self.data[key], self.ttl[key] = value, ttl
        return True


@pytest.fixture(autouse=True)
def memory_cache(monkeypatch):
    fake = MemoryCache()
    monkeypatch.setattr(readings_api, "cache", fake)
    return fake


@pytest.fixture
def client_with():
    def make(rows, visible=None):
        repo = FakeRepo(rows)
        app.dependency_overrides[get_reading_repository] = lambda: repo
        app.dependency_overrides[get_visible_sensor_ids] = lambda: {SID} if visible is None else visible
        return TestClient(app), repo

    yield make
    app.dependency_overrides.clear()


SID = uuid.uuid4()


def _url(**params):
    base = {
        "sensor_ids": str(SID),
        "start": "2026-10-07T00:00:00Z",
        "end": "2026-10-07T06:00:00Z",
    }
    base.update(params)
    return "/api/v1/readings/aggregate?" + "&".join(f"{k}={v}" for k, v in base.items())


def test_endpoint_returns_column_arrays_with_aqi_from_the_mean(client_with):
    rows = [
        (SID, T0, 5.0, 8.0, 3.0, 25.0, 60.0, 1010.0, 3),
        (SID, T0 + timedelta(minutes=10), 35.4, 40.0, 20.0, 26.0, 58.0, 1011.0, 2),
    ]
    client, repo = client_with(rows)
    body = client.get(_url(bucket="10m")).json()
    assert body["bucket"] == "10m"
    s = body["series"][str(SID)]
    assert s["aqi"] == [28, 100]
    assert s["pm2_5"] == [5.0, 35.4]
    assert s["temperature_c"] == [25.0, 26.0]
    assert s["n"] == [3, 2]
    assert len(s["t"]) == 2
    assert repo.calls[0][3] == "10m"


def test_default_bucket_is_used_when_none_is_given(client_with):
    client, repo = client_with([])
    body = client.get(_url()).json()  # 6 hours
    assert body["bucket"] == "raw"
    body = client.get(_url(end="2026-10-14T00:00:00Z")).json()  # 7 days
    assert body["bucket"] == "30m"


def test_fields_subset(client_with):
    rows = [(SID, T0, 5.0, 8.0, 3.0, 25.0, 60.0, 1010.0, 1)]
    client, _ = client_with(rows)
    s = client.get(_url(fields="aqi,humidity", bucket="raw")).json()["series"][str(SID)]
    assert set(s) == {"t", "n", "aqi", "humidity"}


@pytest.mark.parametrize(
    "params, text",
    [
        ({"bucket": "7m"}, "bucket must be one of"),
        ({"end": "2026-10-06T00:00:00Z"}, "end must be after start"),
        ({"fields": "aqi,channel_a"}, "restricted"),
        ({"tz": "Mars/Base"}, "Unknown time zone"),
        ({"start": "2026-10-07T00:00:00", "end": "2026-10-07T06:00:00"}, "time zone"),
        ({"bucket": "5m", "start": "2026-09-01T00:00:00Z"}, "Use '"),
    ],
)
def test_validation_errors(client_with, params, text):
    client, repo = client_with([])
    r = client.get(_url(**params))
    assert r.status_code == 422
    assert text in r.text
    assert repo.calls == []  # rejected before any query


def test_needs_a_sensor_or_a_box(client_with):
    client, _ = client_with([])
    r = client.get("/api/v1/readings/aggregate?start=2026-10-07T00:00:00Z&end=2026-10-07T06:00:00Z")
    assert r.status_code == 422


def test_too_many_sensors(client_with):
    client, _ = client_with([])
    ids = ",".join(str(uuid.uuid4()) for _ in range(41))
    assert client.get(_url(sensor_ids=ids)).status_code == 422


def test_raw_over_the_cap_is_rejected(client_with):
    rows = [(SID, T0 + timedelta(seconds=i), 5.0, None, None, None, None, None, 1) for i in range(1001)]
    client, _ = client_with(rows)
    r = client.get(_url(bucket="raw"))
    assert r.status_code == 422


def test_hidden_or_out_of_area_sensors_are_not_served(client_with):
    rows = [(SID, T0, 5.0, 8.0, 3.0, 25.0, 60.0, 1010.0, 1)]
    client, repo = client_with(rows, visible=set())
    r = client.get(_url(bucket="raw"))
    assert r.status_code == 404
    assert repo.calls == []  # the database is never asked for its readings


def test_only_the_visible_sensors_of_a_request_are_queried(client_with):
    other = uuid.uuid4()
    client, repo = client_with([], visible={SID})
    client.get(_url(sensor_ids=f"{SID},{other}", bucket="raw"))
    assert repo.calls[0][0] == [SID]


def test_hourly_averages_are_kept_briefly_and_revalidate(client_with, memory_cache):
    rows = [(SID, T0, 5.0, 8.0, 3.0, 25.0, 60.0, 1010.0, 3)]
    client, repo = client_with(rows)
    url = _url(bucket="1h", end="2026-10-08T00:00:00Z")
    first = client.get(url)
    second = client.get(url)
    assert first.status_code == second.status_code == 200
    assert first.json() == second.json()
    assert len(repo.calls) == 1  # the second answer came from the cache
    assert list(memory_cache.ttl.values()) == [readings_api.AGGREGATE_TTL_SECONDS]
    # The browser's copy is still good: 304 with no body.
    again = client.get(url, headers={"If-None-Match": first.headers["ETag"]})
    assert again.status_code == 304 and again.content == b""


def test_fine_averages_are_not_cached(client_with, memory_cache):
    client, repo = client_with([])
    client.get(_url(bucket="10m"))
    client.get(_url(bucket="10m"))
    assert len(repo.calls) == 2
    assert memory_cache.data == {}


def test_cache_key_ignores_sensor_order_but_not_the_range():
    a, b = uuid.uuid4(), uuid.uuid4()
    end = T0 + timedelta(days=1)
    key = readings_api.aggregate_cache_key
    assert key([a, b], T0, end, "1h", "UTC", ["aqi"]) == key([b, a], T0, end, "1h", "UTC", ["aqi"])
    assert key([a], T0, end, "1h", "UTC", ["aqi"]) != key([a], T0, end + timedelta(hours=1), "1h", "UTC", ["aqi"])
    assert key([a], T0, end, "1h", "UTC", ["aqi"]) != key([a], T0, end, "1h", "UTC", ["aqi", "pm2_5"])
