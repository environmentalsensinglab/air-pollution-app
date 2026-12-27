"""Place search: city-first ranking, tidy context, caching and error handling."""

import json
import logging
from pathlib import Path

import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

import app.api.v1.map as map_api
from app.services import geocoding

FIXTURE = json.loads((Path(__file__).parent / "fixtures" / "maptiler_search.json").read_text(encoding="utf-8"))


# ---------------------------------------------------------------- ranking

def test_the_city_comes_before_streets_with_the_same_name():
    results = geocoding.parse_features(FIXTURE["eilat_en"])
    assert results[0]["type"] == "city"
    assert results[0]["name"] == "Eilat"
    assert results[0]["context"] == ""  # only the country follows, which is dropped
    # No other city outranks it, and the streets are told apart by the city they are in.
    assert all(r["type"] != "city" for r in results[1:])
    streets = [r for r in results if r["type"] == "street"]
    assert streets and len({r["context"] for r in streets}) == len(streets)
    assert "Tel-Aviv" in " ".join(r["context"] for r in streets)


def test_hebrew_search_ranks_the_city_first_too():
    results = geocoding.parse_features(FIXTURE["herz_he"])
    assert results[0]["type"] == "city"
    assert results[0]["name"] == "הרצליה"


def test_cities_then_areas_then_other_then_streets():
    payload = {"features": [
        {"id": "1", "text": "Herzl", "place_name": "Herzl, Lod, Israel", "place_type": ["address"], "center": [34.9, 31.9]},
        {"id": "2", "text": "Park", "place_name": "Park, Modiin, Israel", "place_type": ["poi"], "center": [35.0, 31.9]},
        {"id": "3", "text": "Hay", "place_name": "Hay, Modiin, Israel", "place_type": ["neighbourhood"], "center": [35.0, 31.9]},
        {"id": "4", "text": "Modiin", "place_name": "Modiin, Israel", "place_type": ["municipality"], "center": [35.0, 31.9]},
    ]}
    assert [r["type"] for r in geocoding.parse_features(payload)] == ["city", "area", "other", "street"]


def test_context_drops_country_and_postal_codes():
    assert geocoding._context("Herzl, 5242510 Ramat Gan, Israel", "Herzl") == "Ramat Gan"
    assert geocoding._context("Eilat, Israel", "Eilat") == ""
    assert geocoding._context("אילת, 6811834 תל־אביב–יפו, ישראל", "אילת") == "תל־אביב–יפו"


def test_at_most_six_and_no_duplicates():
    feats = [
        {"id": str(i), "text": "Herzl", "place_name": f"Herzl, City{i % 8}, Israel",
         "place_type": ["address"], "center": [34.9, 31.9]}
        for i in range(30)
    ]
    out = geocoding.parse_features({"features": feats})
    assert len(out) == geocoding.MAX_SUGGESTIONS
    assert len({(s["name"], s["context"]) for s in out}) == len(out)


def test_features_without_a_position_are_skipped():
    assert geocoding.parse_features({"features": [{"text": "x", "place_name": "x", "place_type": ["address"]}]}) == []


def test_nearby_map_centers_share_a_cache_entry():
    a = geocoding.cache_key("Eilat ", "en", 31.9012, 35.0044)
    b = geocoding.cache_key("eilat", "en", 31.9049, 35.0001)
    assert a == b
    assert a != geocoding.cache_key("eilat", "he", 31.9, 35.0)


# ---------------------------------------------------------------- endpoint

class FakeResponse:
    def __init__(self, status=200, payload=None):
        self.status_code = status
        self._payload = payload or {}

    def json(self):
        return self._payload

    def raise_for_status(self):
        if self.status_code >= 400:
            raise httpx.HTTPStatusError("boom", request=None, response=None)


@pytest.fixture
def client(monkeypatch):
    store, calls, responses, sent_headers = {}, [], [], []

    async def fake_get_or_set(key, factory, ttl=None, cache_if=None):
        if key in store:
            return store[key]
        value = await factory()
        if cache_if is None or cache_if(value):
            store[key] = value
        return value

    class FakeClient:
        def __init__(self, **kw):
            pass

        async def aclose(self):
            pass

        async def get(self, url, params=None, headers=None):
            calls.append((url, params))
            sent_headers.append(headers)
            return responses.pop(0)

    monkeypatch.setattr(map_api, "get_or_set", fake_get_or_set)
    monkeypatch.setattr(map_api.httpx, "AsyncClient", FakeClient)
    monkeypatch.setattr(map_api.settings, "maptiler_server_key", "test-key")
    monkeypatch.setattr(map_api, "_http", None)
    app = FastAPI()
    app.include_router(map_api.router, prefix="/api/v1/map")
    c = TestClient(app)
    c.calls = calls
    c.sent_headers = sent_headers
    c.queue = lambda *items: responses.extend(items)
    return c


def test_endpoint_returns_ranked_suggestions_and_caches(client):
    client.queue(FakeResponse(payload=FIXTURE["eilat_en"]))
    r = client.get("/api/v1/map/search?q=Eilat&lang=en&near_lat=31.9&near_lon=35.0")
    assert r.status_code == 200
    body = r.json()
    assert body[0]["name"] == "Eilat" and body[0]["type"] == "city"
    assert len(body) <= 6
    # Same search again: served from the cache, no second MapTiler call.
    assert client.get("/api/v1/map/search?q=Eilat&lang=en&near_lat=31.9&near_lon=35.0").json() == body
    assert len(client.calls) == 1
    params = client.calls[0][1]
    assert params["autocomplete"] == "true"
    # MapTiler returns no results when "country" is sent; the area is a bbox.
    assert "country" not in params
    assert params["bbox"] == map_api.settings.search_bbox
    assert params["proximity"] == "35.00,31.90"


def test_an_empty_answer_is_not_cached(client):
    client.queue(FakeResponse(payload={"features": []}), FakeResponse(payload=FIXTURE["eilat_en"]))
    assert client.get("/api/v1/map/search?q=Eilat").json() == []
    # Asked again: MapTiler is called again instead of serving the empty answer.
    assert client.get("/api/v1/map/search?q=Eilat").json()[0]["name"] == "Eilat"
    assert len(client.calls) == 2


def test_cache_keys_are_versioned_so_old_empty_entries_are_ignored():
    assert geocoding.cache_key("eilat", "en", None, None).startswith("search:v2:")


@pytest.mark.parametrize("value", ["1,2,3", "a,b,c,d", "35,29,34,33", "34,33,35,29"])
def test_a_bad_search_bbox_is_refused(value):
    from pydantic import ValidationError
    from app.core.config import Settings
    with pytest.raises(ValidationError):
        Settings(search_bbox=value)


def test_the_server_key_is_sent_but_never_returned(client):
    client.queue(FakeResponse(payload=FIXTURE["eilat_en"]))
    r = client.get("/api/v1/map/search?q=Eilat")
    assert client.calls[0][1]["key"] == "test-key"
    assert "test-key" not in r.text


def test_the_search_says_which_site_is_asking(client, monkeypatch):
    # A MapTiler key limited to "allowed HTTP origins" refuses a request without one.
    monkeypatch.setattr(map_api.settings, "public_app_url", "https://air.example.org/")
    client.queue(FakeResponse(payload=FIXTURE["eilat_en"]))
    client.get("/api/v1/map/search?q=Eilat")
    assert client.sent_headers[0] == {
        "Origin": "https://air.example.org",
        "Referer": "https://air.example.org/",
    }


def test_too_short_a_query_returns_nothing_without_calling_the_provider(client):
    assert client.get("/api/v1/map/search?q=E").json() == []
    assert client.calls == []


def test_missing_key_is_a_clear_503(client, monkeypatch):
    monkeypatch.setattr(map_api.settings, "maptiler_server_key", "")
    r = client.get("/api/v1/map/search?q=Eilat")
    assert r.status_code == 503
    assert "not configured" in r.json()["detail"]


def test_a_rejected_key_is_a_502_not_a_leak(client):
    client.queue(FakeResponse(status=403))
    r = client.get("/api/v1/map/search?q=Eilat")
    assert r.status_code == 502
    assert "403" not in r.text and "test-key" not in r.text


def test_the_typed_text_is_never_logged(client, caplog):
    client.queue(FakeResponse(status=500))
    with caplog.at_level(logging.DEBUG):
        client.get("/api/v1/map/search?q=Secret%20Street%2012")
    ours = [r.getMessage() for r in caplog.records if r.name.startswith("app")]
    assert ours, "expected the failure to be logged"
    assert not any("Secret" in m for m in ours)


def test_unknown_language_is_rejected(client):
    assert client.get("/api/v1/map/search?q=Eilat&lang=fr").status_code == 422


def test_one_connection_is_reused_between_lookups(client):
    client.queue(FakeResponse(payload=FIXTURE["eilat_en"]), FakeResponse(payload=FIXTURE["herz_he"]))
    client.get("/api/v1/map/search?q=Eilat")
    first = map_api._http
    client.get("/api/v1/map/search?q=Herzl")
    assert map_api._http is first and first is not None


def test_access_log_never_contains_the_query_string(client, caplog):
    import logging as _l
    from app.core.access_log import AccessLogMiddleware
    from fastapi import FastAPI as _F
    app = _F()
    app.add_middleware(AccessLogMiddleware)

    @app.get("/api/v1/map/search")
    async def search():
        return []

    with caplog.at_level(_l.INFO, logger="app.access"):
        TestClient(app).get("/api/v1/map/search?q=Secret%20Street%2012&near_lat=31.9&near_lon=35.0")
    lines = [r.getMessage() for r in caplog.records if r.name == "app.access"]
    assert lines == [lines[0]] and "/api/v1/map/search" in lines[0] and "-> 200" in lines[0]
    assert "Secret" not in lines[0] and "near_lat" not in lines[0] and "?" not in lines[0]
