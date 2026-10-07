"""Location search: correct status codes, and Nominatim results are cached."""

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

import app.api.v1.map as map_api


@pytest.fixture
def client(monkeypatch):
    store = {}

    async def fake_get_or_set(key, factory, ttl=None):
        if key not in store:
            store[key] = await factory()
        return store[key]

    monkeypatch.setattr(map_api, "get_or_set", fake_get_or_set)
    app = FastAPI()
    app.include_router(map_api.router, prefix="/api/v1/map")
    return TestClient(app)


def test_unknown_place_is_404_not_500(client, monkeypatch):
    async def no_results(params):
        return []

    monkeypatch.setattr(map_api, "_nominatim_search", no_results)
    r = client.get("/api/v1/map/bounds", params={"query": "nowhere-at-all"})
    assert r.status_code == 404
    assert "not found" in r.json()["detail"].lower()


def test_found_place_and_repeat_search_is_cached(client, monkeypatch):
    calls = []

    async def one_result(params):
        calls.append(params["q"])
        return [{"display_name": "Modi'in", "lat": "31.89", "lon": "35.01",
                 "boundingbox": ["31.86", "31.93", "34.97", "35.06"]}]

    monkeypatch.setattr(map_api, "_nominatim_search", one_result)
    for _ in range(2):
        r = client.get("/api/v1/map/bounds",
                       params={"query": "Modiin", "near_lat": 31.8969, "near_lon": 35.0088})
        assert r.status_code == 200
        assert r.json()["lat"] == 31.89
    assert calls == ["Modiin"]  # second search served from cache
