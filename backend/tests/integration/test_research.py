"""Researcher endpoints against Postgres: access, coverage, exports, preview, script."""

import csv
import io
import json
import uuid
from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import select

from app.core.security import hash_password
from app.core.time import now_utc
from app.models.polling import PollingBox
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.models.user import AuditLog, User

pytestmark = pytest.mark.integration

PASSWORD = "correct horse battery"
T0 = datetime(2026, 3, 1, 10, 0, tzinfo=timezone.utc)  # 12:00 in Israel


async def account(db, client, role="researcher", **extra):
    email = f"{role}-{uuid.uuid4().hex[:6]}@example.org"
    fields = dict(is_active=True, created_at=now_utc(), failed_login_attempts=0) | extra
    db.add(User(email=email, hashed_password=hash_password(PASSWORD),
                full_name="R. Searcher", role=role, **fields))
    await db.commit()
    r = await client.post("/api/v1/auth/login", json={"email": email, "password": PASSWORD})
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


async def seed(db):
    """Two sensors with readings, one hidden; a box around both."""
    db.add(PollingBox(name="Test area", north=31.4, south=31.1, east=35.0, west=34.6, is_active=True))
    a = Sensor(provider="PurpleAir", provider_sensor_id=200, name="Beta", lat=31.25, lon=34.79,
               is_active=True, is_hidden=False)
    b = Sensor(provider="PurpleAir", provider_sensor_id=100, name="Alpha", display_name="Alpha roof",
               lat=31.26, lon=34.8, is_active=True, is_hidden=True)
    db.add_all([a, b])
    await db.flush()

    def r(sensor, minutes, pm, **extra):
        values = dict(pm2_5=pm, pm10_0=pm * 2, temperature_c=30.0, humidity=40.0, pressure=1010.0,
                      pm2_5_atm_a=pm - 1, pm2_5_atm_b=pm + 1, confidence=100, health_status="ok",
                      channel_disagreement=False) | extra
        return Reading(id=uuid.uuid4(), sensor_id=sensor.id,
                       timestamp=T0 + timedelta(minutes=minutes), **values)

    db.add_all([
        r(a, 0, 10.0), r(a, 5, 20.0), r(a, 10, 999.0, health_status="offline"), r(a, 65, 40.0),
        r(b, 2, 5.0),
    ])
    await db.commit()
    return a, b


def parse_csv(body: bytes):
    text = body.decode("utf-8")
    assert text.startswith("﻿")
    lines = text[1:].splitlines()
    comments = [line for line in lines if line.startswith("#")]
    table = list(csv.DictReader(io.StringIO("\n".join(line for line in lines if not line.startswith("#")))))
    return comments, table


EXPORT = "/api/v1/research/export"
WINDOW = {"start": "2026-03-01T00:00:00Z", "end": "2026-03-02T00:00:00Z"}


async def test_only_researchers_and_admins(client, db):
    assert (await client.get("/api/v1/research/fields")).status_code == 401
    researcher = await account(db, client)
    admin = await account(db, client, role="admin")
    for headers in (researcher, admin):
        r = await client.get("/api/v1/research/fields", headers=headers)
        assert r.status_code == 200
        names = {f["name"] for f in r.json()["fields"]}
        assert {"pm2_5", "pm2_5_a", "pm2_5_cf_1", "count_0_3_um", "health_status"} <= names
    blocked = await account(db, client, must_change_password=True)
    assert (await client.get("/api/v1/research/fields", headers=blocked)).status_code == 403


async def test_sensors_list_shows_coverage_including_hidden(client, db):
    await seed(db)
    headers = await account(db, client)
    rows = (await client.get("/api/v1/research/sensors", headers=headers)).json()
    assert [s["sensor_index"] for s in rows] == [100, 200]
    alpha, beta = rows
    assert alpha["hidden"] is True and alpha["name"] == "Alpha roof"
    assert beta["first_reading"].startswith("2026-03-01T10:00")
    assert beta["last_reading"].startswith("2026-03-01T11:05")


async def test_raw_csv_export(client, db):
    await seed(db)
    headers = await account(db, client)
    r = await client.get(EXPORT, headers=headers, params={
        **WINDOW, "sensors": "200,100", "bucket": "raw",
        "fields": "aqi,pm2_5,pm2_5_a,temperature_est_c,health_status",
    })
    assert r.status_code == 200, r.text
    assert r.headers["content-type"].startswith("text/csv")
    assert "attachment" in r.headers["content-disposition"]
    comments, rows = parse_csv(r.content)
    assert any("PurpleAir community sensors" in c for c in comments)
    assert any("temperature_est_c °C" in c for c in comments)
    # Sensor order by index; every stored reading, offline ones included.
    assert [row["sensor_index"] for row in rows] == ["100", "200", "200", "200", "200"]
    first = rows[1]
    assert first["timestamp_utc"] == "2026-03-01T10:00:00Z"
    assert first["timestamp_local"] == "2026-03-01T12:00:00+02:00"
    assert float(first["pm2_5"]) == 10.0 and float(first["pm2_5_a"]) == 9.0
    assert first["aqi"] == "53"
    assert float(first["temperature_est_c"]) == pytest.approx(1.0227 * 30 - 4.80506, abs=1e-3)
    assert first["n"] == "1" and first["source"] == "our_database"
    assert rows[3]["health_status"] == "offline"


async def test_hourly_export_averages_and_skips_offline(client, db):
    await seed(db)
    headers = await account(db, client)
    r = await client.get(EXPORT, headers=headers, params={
        **WINDOW, "sensors": "200", "bucket": "1h", "fields": "pm2_5,pm10_0,aqi", "comments": "false",
    })
    comments, rows = parse_csv(r.content)
    assert comments == []
    assert [(row["timestamp_utc"], row["pm2_5"], row["n"]) for row in rows] == [
        ("2026-03-01T10:00:00Z", "15.0", "2"),
        ("2026-03-01T11:00:00Z", "40.0", "1"),
    ]
    assert rows[0]["pm10_0"] == "30.0"
    assert rows[0]["aqi"] == "62"  # from the mean PM2.5 (15.0), not a mean of AQIs


async def test_json_export_and_preview(client, db):
    await seed(db)
    headers = await account(db, client)
    r = await client.get(EXPORT, headers=headers, params={**WINDOW, "sensors": "200", "bucket": "raw",
                                                          "format": "json", "fields": "pm2_5"})
    body = json.loads(r.content)
    assert body["meta"]["bucket"] == "raw" and body["meta"]["fields"][0]["unit"] == "µg/m³"
    assert body["columns"][-2:] == ["n", "source"]
    assert len(body["rows"]) == 4

    preview = await client.get("/api/v1/research/readings", headers=headers,
                               params={**WINDOW, "sensors": "200", "bucket": "raw", "limit": 2})
    data = preview.json()
    assert len(data["rows"]) == 2 and data["truncated"] is True


async def test_whole_area_and_date_only_bounds(client, db):
    await seed(db)
    headers = await account(db, client)
    box = (await db.execute(select(PollingBox))).scalar_one()
    r = await client.get(EXPORT, headers=headers, params={
        "start": "2026-03-01", "end": "2026-03-02", "box_id": str(box.id), "bucket": "1d",
        "fields": "pm2_5", "comments": "false",
    })
    _, rows = parse_csv(r.content)
    # A local day in Israel starts at 22:00 UTC the evening before.
    assert {row["timestamp_utc"] for row in rows} == {"2026-02-28T22:00:00Z"}
    assert [row["sensor_index"] for row in rows] == ["100", "200"]


@pytest.mark.parametrize("params,status,text", [
    ({"sensors": "999"}, 404, "download script"),
    ({"sensors": "200", "bucket": "1h", "fields": "health_status"}, 422, "bucket=raw"),
    ({"sensors": "200", "fields": "nonsense"}, 422, "Unknown fields"),
    ({"sensors": "200", "bucket": "5m"}, 422, "bucket must be"),
    ({}, 422, "Choose sensors"),
])
async def test_bad_requests_are_explained(client, db, params, status, text):
    await seed(db)
    headers = await account(db, client)
    r = await client.get(EXPORT, headers=headers, params={**WINDOW, **params})
    assert r.status_code == status
    assert text in r.text


async def test_exports_are_logged_and_limited(client, db):
    await seed(db)
    headers = await account(db, client)
    params = {**WINDOW, "sensors": "200", "bucket": "1h"}
    for _ in range(20):
        assert (await client.get(EXPORT, headers=headers, params=params)).status_code == 200
    r = await client.get(EXPORT, headers=headers, params=params)
    assert r.status_code == 429 and "Retry-After" in r.headers
    entries = (await db.execute(select(AuditLog).where(AuditLog.action == "research_export"))).scalars().all()
    assert len(entries) == 20
    assert entries[0].details == {"sensors": 1, "days": 1.0, "bucket": "1h", "fields": 6, "format": "csv"}


async def test_script_is_filled_in_and_runs_as_python(client, db):
    await seed(db)
    headers = await account(db, client)
    r = await client.get("/api/v1/research/script", headers=headers, params={
        **WINDOW, "sensors": "200,12345", "bucket": "30m", "fields": "pm2_5,humidity_est",
        "extra_fields": "voc",
    })
    assert r.status_code == 200, r.text
    assert 'filename="download_air_quality.py"' in r.headers["content-disposition"]
    namespace: dict = {}
    exec(compile(r.text, "download_air_quality.py", "exec"), namespace)
    config = namespace["CONFIG"]
    assert config == {
        "api_url": "http://testserver/api/v1",
        "sensors": [200, 12345],
        "start": "2026-03-01T00:00:00Z",
        "end": "2026-03-02T00:00:00Z",
        "bucket": "30m",
        "fields": ["pm2_5", "humidity_est"],
        "extra_fields": ["voc"],
        "tz": "Asia/Jerusalem",
    }
    assert "research_script" in {a for (a,) in (await db.execute(select(AuditLog.action))).all()}
    bad = await client.get("/api/v1/research/script", headers=headers,
                           params={**WINDOW, "sensors": "1", "extra_fields": "x; rm -rf"})
    assert bad.status_code == 422


async def test_coverage_splits_at_gaps(client, db):
    a, _ = await seed(db)  # sensor 200: 10:00, 10:05, 10:10, then 11:05
    headers = await account(db, client)
    r = await client.get("/api/v1/research/coverage", headers=headers,
                         params={**WINDOW, "sensors": "200,100,555"})
    spans = r.json()["sensors"]
    assert spans["200"] == [
        ["2026-03-01T10:00:00+00:00", "2026-03-01T10:10:00+00:00"],
        ["2026-03-01T11:05:00+00:00", "2026-03-01T11:05:00+00:00"],
    ]
    assert len(spans["100"]) == 1 and "555" not in spans


LINK = "/api/v1/research/download-link"


async def link(client, headers, **params):
    r = await client.post(LINK, params=params, headers=headers)
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["expires_in"] == 120
    assert "/api/v1/research/download?ticket=" in body["url"]
    return body["url"].split("://", 1)[1].split("/", 1)[1]  # path and query, for the test client


async def test_download_link_streams_export_without_a_login_header(client, db):
    await seed(db)
    headers = await account(db, client)
    url = await link(client, headers, kind="export", sensors="200", bucket="raw",
                     fields="pm2_5", format="csv", comments="false", **WINDOW)
    r = await client.get("/" + url)  # no Authorization header
    assert r.status_code == 200
    assert "attachment" in r.headers["content-disposition"]
    comments, table = parse_csv(r.content)
    assert comments == [] and [row["pm2_5"] for row in table][:2] == ["10.0", "20.0"]
    # The download is the export: logged as one.
    logged = (await db.execute(select(AuditLog).where(AuditLog.action == "research_export"))).scalars().all()
    assert len(logged) == 1

    url = await link(client, headers, kind="export", sensors="200", format="json", **WINDOW)
    r = await client.get("/" + url)
    assert r.status_code == 200 and r.headers["content-type"].startswith("application/json")


async def test_download_link_for_the_script(client, db):
    await seed(db)
    headers = await account(db, client)
    url = await link(client, headers, kind="script", sensors="200,987654", extra_fields="voc", **WINDOW)
    r = await client.get("/" + url)
    assert r.status_code == 200
    assert "987654" in r.text and "'voc'" in r.text
    compile(r.text, "download_air_quality.py", "exec")


async def test_download_link_checks_the_selection_first(client, db):
    await seed(db)
    headers = await account(db, client)
    r = await client.post(LINK, params={"kind": "export", "sensors": "987654", **WINDOW}, headers=headers)
    assert r.status_code == 404 and "987654" in r.json()["detail"]
    r = await client.post(LINK, params={"kind": "script", "sensors": "200", "extra_fields": "no way", **WINDOW},
                          headers=headers)
    assert r.status_code == 422
    r = await client.post(LINK, params={"kind": "export", "sensors": "200", "format": "xml", **WINDOW},
                          headers=headers)
    assert r.status_code == 422
    assert (await client.post(LINK, params={"kind": "export", "sensors": "200", **WINDOW})).status_code == 401


async def test_bad_or_stale_download_links_are_refused(client, db):
    from jose import jwt
    from app.core.config import settings
    from app.core.security import ALGORITHM

    await seed(db)
    headers = await account(db, client)
    url = await link(client, headers, kind="export", sensors="200", **WINDOW)
    ticket = url.split("ticket=", 1)[1]
    claims = jwt.decode(ticket, settings.secret_key, algorithms=[ALGORITHM])

    def sign(**change):
        return jwt.encode(claims | change, settings.secret_key, algorithm=ALGORITHM)

    def get(t):
        return client.get("/api/v1/research/download", params={"ticket": t})

    assert (await get(ticket[:-3] + "abc")).status_code == 410  # tampered
    assert (await get(sign(exp=int(datetime.now(timezone.utc).timestamp()) - 1))).status_code == 410
    assert (await get(sign(purpose="something-else"))).status_code == 410
    assert (await get(jwt.encode(claims, "another-secret", algorithm=ALGORITHM))).status_code == 410
    # A link can't be used as a login token.
    r = await client.get("/api/v1/research/fields", headers={"Authorization": f"Bearer {ticket}"})
    assert r.status_code == 401

    # The account is checked again when the link is opened.
    user = (await db.execute(select(User).where(User.id == uuid.UUID(claims["sub"])))).scalar_one()
    user.deactivated_at = now_utc()
    await db.commit()
    assert (await get(ticket)).status_code == 403
