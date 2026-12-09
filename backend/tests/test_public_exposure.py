"""What the public API may and may not reveal (no database needed)."""

import uuid
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import pytest
from fastapi.testclient import TestClient

from app.dependencies import get_sensor_repository
from app.main import app
from app.models.reading import Reading
from app.repositories.reading import PUBLIC_READING_FIELDS, serialize_reading
from app.repositories.sensor import box_ids_containing


def _reading():
    return Reading(
        id=uuid.uuid4(), sensor_id=uuid.uuid4(),
        timestamp=datetime.now(timezone.utc) - timedelta(minutes=2),
        pm2_5=5.1, pm2_5_10min=8.6, pm2_5_atm_a=5.0, pm2_5_atm_b=5.2,
        pm2_5_cf_1=7.0, pm2_5_corrected=4.4, aqi_value=28,
        temperature_c=30.0, temperature_est_c=25.9, humidity=40.0, humidity_est=65.0,
        confidence=100, channel_flags=0, health_status="ok", channel_disagreement=False,
    )


def test_public_reading_keeps_ab_and_corrected_but_not_diagnostics():
    data = serialize_reading(_reading())
    assert set(data) <= PUBLIC_READING_FIELDS
    assert data["pm2_5_a"] == 5.0 and data["pm2_5_b"] == 5.2
    assert data["pm2_5_corrected"] == 4.4
    for private in ("pm2_5_cf_1", "temperature_c_raw", "humidity_raw", "confidence",
                    "channel_flags", "channel_a_status", "temperature_a"):
        assert private not in data


def test_full_reading_has_the_diagnostics_for_researchers():
    data = serialize_reading(_reading(), full=True)
    assert data["pm2_5_cf_1"] == 7.0 and data["confidence"] == 100
    assert data["temperature_c_raw"] == 30.0


def test_visibility_follows_the_active_boxes():
    box = SimpleNamespace(id="b1", south=31.8, north=32.0, west=34.9, east=35.1)
    assert box_ids_containing(31.9, 35.0, [box]) == ["b1"]
    assert box_ids_containing(32.5, 35.0, [box]) == []


class FakeSensorRepo:
    def __init__(self, sensors, visible):
        self.sensors, self.visible = sensors, visible

    async def get_all(self):
        return self.sensors

    async def get_by_id(self, sensor_id):
        return next((s for s in self.sensors if s.id == sensor_id), None)

    async def visible_ids(self):
        return self.visible


def _sensor(**kw):
    base = dict(
        id=uuid.uuid4(), provider="purpleair", provider_sensor_id=1, name="S",
        display_name=None, lat=31.9, lon=35.0, is_active=True, is_hidden=False,
        created_at=datetime.now(timezone.utc), updated_at=datetime.now(timezone.utc),
        last_seen_at=None,
    )
    base.update(kw)
    return SimpleNamespace(**base)


@pytest.fixture
def client_for():
    def make(sensors, visible):
        app.dependency_overrides[get_sensor_repository] = lambda: FakeSensorRepo(sensors, visible)
        return TestClient(app)
    yield make
    app.dependency_overrides.clear()


def test_a_hidden_sensor_is_not_found_by_id(client_for):
    shown, hidden = _sensor(), _sensor(is_hidden=True)
    client = client_for([shown, hidden], {shown.id})
    assert client.get(f"/api/v1/sensors/{hidden.id}").status_code == 404
    assert client.get(f"/api/v1/sensors/{shown.id}").status_code == 200


def test_the_sensor_list_leaves_out_hidden_sensors(client_for):
    shown, hidden = _sensor(), _sensor(is_hidden=True)
    ids = [s["id"] for s in client_for([shown, hidden], {shown.id}).get("/api/v1/sensors/").json()]
    assert ids == [str(shown.id)]


@pytest.mark.parametrize("method, path", [
    ("post", "/api/v1/readings/"),
    ("post", "/api/v1/readings/bulk"),
    ("get", "/api/v1/readings/latest"),
    ("get", f"/api/v1/readings/sensor/{uuid.uuid4()}"),
    ("get", f"/api/v1/readings/sensor/{uuid.uuid4()}/latest"),
    ("get", "/api/v1/map/sensors-in-bounds?north=1&south=0&east=1&west=0"),
])
def test_removed_endpoints_are_gone(method, path):
    assert getattr(TestClient(app), method)(path).status_code in (404, 405)


def test_root_does_not_reveal_the_environment():
    body = TestClient(app).get("/").json()
    assert "environment" not in body and "features" not in body
