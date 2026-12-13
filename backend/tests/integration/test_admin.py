"""Administrator endpoints against Postgres: users, keys, areas, sensors, settings, status, log."""

import re
import uuid
from datetime import timedelta

import httpx
import pytest
from cryptography.fernet import Fernet
from sqlalchemy import select

from app.core.config import settings
from app.core.security import hash_password
from app.core.time import now_utc
from app.models.polling import AppSetting, PollingBox, PollRun, SystemHeartbeat
from app.models.purpleair_key import PurpleAirKey
from app.models.sensor import Sensor
from app.models.user import AuditLog, User, UserSession
from app.services import purpleair_keys

pytestmark = pytest.mark.integration

PASSWORD = "correct horse battery"
GOOD_KEY = "AAAA-GOOD-READ-KEY-1234"
WRITE_KEY = "BBBB-WRITE-KEY-5678"
API = "/api/v1/admin"


async def account(db, client, role="admin", login=True):
    email = f"{role}-{uuid.uuid4().hex[:6]}@example.org"
    user = User(email=email, hashed_password=hash_password(PASSWORD), full_name=f"{role.title()} Person",
                role=role, is_active=True, created_at=now_utc(), failed_login_attempts=0)
    db.add(user)
    await db.commit()
    if not login:
        return user, None
    r = await client.post("/api/v1/auth/login", json={"email": email, "password": PASSWORD})
    return user, {"Authorization": f"Bearer {r.json()['access_token']}"}


@pytest.fixture
def purpleair(monkeypatch):
    """A fake PurpleAir: keys, organization points and sensors in an area."""
    calls = []

    async def fake_get(path, key, params=None):
        calls.append((path, key, params))
        request = httpx.Request("GET", f"https://api.purpleair.com/v1{path}")
        if key not in (GOOD_KEY, WRITE_KEY):
            return httpx.Response(403, json={"error": "ApiKeyInvalidError"}, request=request)
        if path == "/keys":
            return httpx.Response(200, json={"api_key_type": "READ" if key == GOOD_KEY else "WRITE"},
                                  request=request)
        if path == "/organization":
            return httpx.Response(200, json={"remaining_points": 750000}, request=request)
        if path == "/sensors":
            return httpx.Response(200, json={"fields": ["sensor_index", "name"],
                                             "data": [[1, "a"], [2, "b"], [3, "c"]]}, request=request)
        return httpx.Response(404, request=request)

    monkeypatch.setattr(purpleair_keys, "purpleair_get", fake_get)
    monkeypatch.setattr(settings, "data_encryption_keys", Fernet.generate_key().decode())
    return calls


async def test_admins_only(client, db):
    _, researcher = await account(db, client, role="researcher")
    assert (await client.get(f"{API}/status", headers=researcher)).status_code == 403
    assert (await client.get(f"{API}/settings")).status_code == 401


# ------------------------------------------------------------------ users

async def test_role_changes_and_deactivation(client, db):
    me, admin = await account(db, client)
    other, other_headers = await account(db, client, role="researcher")

    # Nobody changes their own account, so there is always an active admin.
    r = await client.patch(f"{API}/users/{me.id}", json={"role": "researcher"}, headers=admin)
    assert r.status_code == 409 and r.json()["detail"] == "not_yourself"
    r = await client.patch(f"{API}/users/{me.id}", json={"active": False}, headers=admin)
    assert r.status_code == 409

    r = await client.patch(f"{API}/users/{other.id}", json={"role": "admin"}, headers=admin)
    assert r.status_code == 200 and r.json()["role"] == "admin"
    r = await client.patch(f"{API}/users/{other.id}", json={"active": False}, headers=admin)
    assert r.json()["status"] == "deactivated"
    # Deactivating logs out everywhere.
    assert (await client.get("/api/v1/auth/me", headers=other_headers)).status_code == 401
    active = (await db.execute(select(UserSession).where(
        UserSession.user_id == other.id, UserSession.is_active.is_(True)))).scalars().all()
    assert active == []
    r = await client.patch(f"{API}/users/{other.id}", json={"active": True}, headers=admin)
    assert r.json()["status"] == "active"
    assert (await client.patch(f"{API}/users/{uuid.uuid4()}", json={"active": True},
                               headers=admin)).status_code == 404

    actions = (await db.execute(select(AuditLog.action))).scalars().all()
    assert {"user_role_changed", "user_deactivated", "user_reactivated"} <= set(actions)


# ------------------------------------------------------------ PurpleAir keys

async def test_keys_are_checked_encrypted_and_switched(client, db, purpleair, monkeypatch):
    monkeypatch.setattr(purpleair_keys, "PURPLEAIR_API_KEY", "ENV-KEY-0000")
    _, admin = await account(db, client)

    listing = (await client.get(f"{API}/keys", headers=admin)).json()
    assert listing["in_use"] == {"source": "environment", "hint": "0000", "label": None}
    assert listing["encryption_ready"] is True

    r = await client.post(f"{API}/keys", json={"label": "bad", "key": "NOT-A-REAL-KEY"}, headers=admin)
    assert r.status_code == 400 and r.json()["detail"] == "key_rejected"
    r = await client.post(f"{API}/keys", json={"label": "write", "key": WRITE_KEY}, headers=admin)
    assert r.json()["detail"] == "key_not_read"

    r = await client.post(f"{API}/keys", json={"label": "Lab key", "key": GOOD_KEY}, headers=admin)
    assert r.status_code == 201
    body = r.json()
    assert body["key"]["hint"] == "1234" and body["key"]["is_active"] and body["remaining_points"] == 750000
    first_id = body["key"]["id"]
    # Stored encrypted, never in the clear or in the log.
    stored = (await db.execute(select(PurpleAirKey))).scalar_one()
    assert GOOD_KEY not in stored.encrypted_key
    assert purpleair_keys.decrypt(stored.encrypted_key) == GOOD_KEY
    log = (await db.execute(select(AuditLog).where(AuditLog.action == "purpleair_key_added"))).scalar_one()
    assert GOOD_KEY not in str(log.details)
    assert GOOD_KEY not in r.text

    # The poller's key is now the stored one.
    in_use = await purpleair_keys.active_key(db)
    assert (in_use.key, in_use.source) == (GOOD_KEY, "database")

    # A second key added without activating; then activated: only one is active.
    r = await client.post(f"{API}/keys", json={"label": "Spare", "key": GOOD_KEY, "activate": False},
                          headers=admin)
    second_id = r.json()["key"]["id"]
    assert (await client.post(f"{API}/keys/{second_id}/activate", headers=admin)).json()["is_active"]
    keys = {k["id"]: k for k in (await client.get(f"{API}/keys", headers=admin)).json()["keys"]}
    assert keys[second_id]["is_active"] and not keys[first_id]["is_active"]

    # The key in use can't be deleted; after deactivating, the environment key is used again.
    assert (await client.delete(f"{API}/keys/{second_id}", headers=admin)).json()["detail"] == "key_in_use"
    await client.post(f"{API}/keys/{second_id}/deactivate", headers=admin)
    assert (await purpleair_keys.active_key(db)).source == "environment"
    assert (await client.delete(f"{API}/keys/{second_id}", headers=admin)).status_code == 204

    r = await client.post(f"{API}/keys/{first_id}/check", headers=admin)
    assert r.json()["ok"] is True


async def test_keys_need_the_encryption_key(client, db, purpleair, monkeypatch):
    monkeypatch.setattr(settings, "data_encryption_keys", "")
    _, admin = await account(db, client)
    r = await client.post(f"{API}/keys", json={"label": "Lab key", "key": GOOD_KEY}, headers=admin)
    assert r.status_code == 503 and r.json()["detail"] == "encryption_key_missing"
    assert purpleair == []  # not even sent to PurpleAir
    assert (await client.get(f"{API}/keys", headers=admin)).json()["encryption_ready"] is False


# ------------------------------------------------------------- polling areas

AREA = {"name": "Modiin center", "north": 31.92, "south": 31.87, "east": 35.04, "west": 34.98}


async def test_areas_estimate_add_pause_delete(client, db, purpleair, monkeypatch):
    monkeypatch.setattr(purpleair_keys, "PURPLEAIR_API_KEY", GOOD_KEY)
    _, admin = await account(db, client)
    db.add(Sensor(provider="PurpleAir", provider_sensor_id=10, name="Inside", lat=31.9, lon=35.0,
                  is_active=True, is_hidden=False))
    await db.commit()

    bounds = {k: AREA[k] for k in ("north", "south", "east", "west")}
    r = await client.post(f"{API}/areas/estimate", json=bounds, headers=admin)
    assert r.status_code == 200
    est = r.json()
    assert est["sensors"] == 3 and est["sensors_stored"] == 1
    assert est["points_per_month_estimate"] == 3 * est["fields_per_poll"] * est["polls_per_month"]
    assert purpleair[-2][2]["nwlat"] == 31.92  # the area went to PurpleAir with the key

    bad = {**AREA, "north": 31.0}
    assert (await client.post(f"{API}/areas", json=bad, headers=admin)).status_code == 422
    huge = {**AREA, "north": 34.0}
    assert (await client.post(f"{API}/areas", json=huge, headers=admin)).status_code == 422

    r = await client.post(f"{API}/areas", json=AREA, headers=admin)
    assert r.status_code == 201
    area = r.json()
    assert area["active"] and area["sensors_stored"] == 1
    dup = {**AREA, "name": "MODIIN CENTER"}
    assert (await client.post(f"{API}/areas", json=dup, headers=admin)).json()["detail"] == "name_taken"

    r = await client.patch(f"{API}/areas/{area['id']}", json={"active": False}, headers=admin)
    assert r.json()["active"] is False
    box = await db.get(PollingBox, uuid.UUID(area["id"]))
    box.next_poll_at = now_utc() + timedelta(hours=1)
    await db.commit()
    r = await client.patch(f"{API}/areas/{area['id']}", json={"active": True, "name": "Center"}, headers=admin)
    assert r.json()["name"] == "Center"
    await db.refresh(box)
    assert box.next_poll_at is None  # polled at the next run

    assert len((await client.get(f"{API}/areas", headers=admin)).json()) == 1
    assert (await client.delete(f"{API}/areas/{area['id']}", headers=admin)).status_code == 204
    assert (await db.execute(select(Sensor))).scalars().all()  # sensors stay
    actions = set((await db.execute(select(AuditLog.action))).scalars().all())
    assert {"area_added", "area_changed", "area_deleted"} <= actions


async def test_estimate_needs_a_key(client, db, purpleair, monkeypatch):
    monkeypatch.setattr(purpleair_keys, "PURPLEAIR_API_KEY", "")
    _, admin = await account(db, client)
    bounds = {k: AREA[k] for k in ("north", "south", "east", "west")}
    r = await client.post(f"{API}/areas/estimate", json=bounds, headers=admin)
    assert r.status_code == 409 and r.json()["detail"] == "no_purpleair_key"


# ------------------------------------------------------------------- sensors

async def test_rename_and_hide_a_sensor(client, db):
    _, admin = await account(db, client)
    db.add(Sensor(provider="PurpleAir", provider_sensor_id=77, name="PA name", lat=31.9, lon=35.0,
                  is_active=True, is_hidden=False))
    db.add(PollingBox(name="Around it", north=32.0, south=31.8, east=35.1, west=34.9, is_active=True,
                      sort_order=0, consecutive_failures=0))
    await db.commit()

    assert len((await client.get("/api/v1/sensors/")).json()) == 1
    r = await client.patch(f"{API}/sensors/77", json={"display_name": " Roof ", "hidden": True}, headers=admin)
    assert r.json()["display_name"] == "Roof" and r.json()["hidden"] is True
    assert (await client.get("/api/v1/sensors/")).json() == []  # gone from the public list

    r = await client.patch(f"{API}/sensors/77", json={"display_name": ""}, headers=admin)
    assert r.json()["display_name"] is None and r.json()["hidden"] is True
    assert (await client.patch(f"{API}/sensors/78", json={"hidden": False}, headers=admin)).status_code == 404
    listed = (await client.get(f"{API}/sensors", headers=admin)).json()
    assert listed[0]["sensor_index"] == 77 and listed[0]["purpleair_name"] == "PA name"


# ------------------------------------------------------------------ settings

async def test_polling_interval(client, db):
    _, admin = await account(db, client)
    s = (await client.get(f"{API}/settings", headers=admin)).json()
    assert s["polling_interval_seconds"] == s["limits"]["polling_interval_seconds"]["default"]
    assert (await client.put(f"{API}/settings/polling-interval", json={"seconds": 10},
                             headers=admin)).status_code == 422
    r = await client.put(f"{API}/settings/polling-interval", json={"seconds": 600}, headers=admin)
    assert r.json()["polling_interval_seconds"] == 600
    stored = (await db.execute(select(AppSetting.value).where(
        AppSetting.key == "polling_interval_seconds"))).scalar_one()
    assert stored == "600"


async def test_lowering_retention_needs_an_emailed_code(client, db, outbox):
    me, admin = await account(db, client)
    url = f"{API}/settings/retention"
    current = (await client.get(f"{API}/settings", headers=admin)).json()["data_retention_days"]

    # Raising applies at once.
    r = await client.post(url, json={"days": current + 100}, headers=admin)
    assert r.status_code == 200 and r.json()["data_retention_days"] == current + 100

    # Lowering: a code by email first.
    r = await client.post(url, json={"days": 90}, headers=admin)
    assert r.status_code == 202 and r.json()["code_sent"]
    to, _subject, body = outbox[-1]
    assert to == me.email
    code = re.search(r"\b(\d{6})\b", body).group(1)

    # The code is for 90 days only, and a wrong code counts as an attempt.
    assert (await client.post(url, json={"days": 60, "code": code}, headers=admin)).json()["detail"] == "code_invalid"
    assert (await client.post(url, json={"days": 90, "code": "000000" if code != "000000" else "111111"},
                              headers=admin)).status_code == 400
    r = await client.post(url, json={"days": 90, "code": code}, headers=admin)
    assert r.status_code == 200 and r.json()["data_retention_days"] == 90
    # Used once only.
    await client.post(url, json={"days": 200}, headers=admin)
    assert (await client.post(url, json={"days": 90, "code": code}, headers=admin)).status_code == 400

    entries = (await db.execute(select(AuditLog).where(AuditLog.action == "setting_changed"))).scalars().all()
    assert all(code not in str(e.details) for e in entries)


async def test_five_wrong_codes_spend_the_code(client, db, outbox):
    _, admin = await account(db, client)
    url = f"{API}/settings/retention"
    await client.post(url, json={"days": 60}, headers=admin)
    code = re.search(r"\b(\d{6})\b", outbox[-1][2]).group(1)
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        await client.post(url, json={"days": 60, "code": wrong}, headers=admin)
    assert (await client.post(url, json={"days": 60, "code": code}, headers=admin)).status_code == 400


# -------------------------------------------------------- status and the log

async def test_status_and_activity_log(client, db, purpleair, monkeypatch):
    monkeypatch.setattr(purpleair_keys, "PURPLEAIR_API_KEY", GOOD_KEY)
    me, admin = await account(db, client)
    box = PollingBox(name="Area", north=31.9, south=31.8, east=35.0, west=34.9, is_active=True,
                     sort_order=0, consecutive_failures=0)
    db.add(box)
    await db.flush()
    db.add(SystemHeartbeat(name="poll_tick", last_beat=now_utc()))
    db.add(PollRun(box_id=box.id, started_at=now_utc(), status="error", error="timeout",
                   sensors_fetched=0, readings_inserted=0, duplicates=0, failed=0))
    await db.commit()

    s = (await client.get(f"{API}/status", headers=admin)).json()
    assert s["poller"]["running"] is True
    assert s["failures_24h"] == 1 and s["recent_polls"][0]["area"] == "Area"
    assert s["database_bytes"] > 0 and s["remaining_points"] == 750000
    assert s["purpleair_key"]["source"] == "environment"

    for i in range(3):
        await client.put(f"{API}/settings/polling-interval", json={"seconds": 300 + i * 60}, headers=admin)
    page = (await client.get(f"{API}/audit", params={"action": "setting_changed", "limit": 2},
                             headers=admin)).json()
    assert len(page["entries"]) == 2 and page["next_before"]
    assert page["entries"][0]["actor"]["email"] == me.email
    assert page["entries"][0]["details"] == {"from": 360, "to": 420}
    rest = (await client.get(f"{API}/audit", params={"action": "setting_changed", "before": page["next_before"]},
                             headers=admin)).json()
    assert len(rest["entries"]) == 1 and rest["next_before"] is None
    assert "setting_changed" in page["actions"]
