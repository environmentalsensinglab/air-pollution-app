#!/usr/bin/env python3
"""
Download air quality readings chosen in the Air Quality Monitor app.

    python download_air_quality.py            (asks for your login)
    python download_air_quality.py --out data.csv

Needs Python 3.9 or newer and nothing else. On Windows, if it asks for time
zone data, run:  pip install tzdata

Where the data comes from:
- From the Air Quality Monitor database, for every sensor and period it holds,
  when it stores every column you asked for.
- Straight from PurpleAir otherwise: sensors it doesn't poll, dates before or
  after what it holds, or PurpleAir columns it doesn't store. This uses YOUR
  PurpleAir API key (https://develop.purpleair.com), taken from the
  PURPLEAIR_API_KEY environment variable or asked when needed. The key is sent
  only to PurpleAir, and fetching costs points from your PurpleAir account.

The result is one CSV file; its "source" column says where each row came from.
Rows from our database come first, then rows from PurpleAir; sort by
sensor_index and timestamp_utc if you need one order.
"""

CONFIG = {}  # filled in by the server when you download this script

import argparse
import csv
import getpass
import io
import json
import math
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

PURPLEAIR_API = os.environ.get("PURPLEAIR_API_URL", "https://api.purpleair.com/v1")  # override for testing
USER_AGENT = "air-quality-monitor-download-script/1"
# Longest period PurpleAir returns in one history request, by average (minutes -> days).
PA_WINDOW_DAYS = {0: 2, 10: 3, 30: 7, 60: 14, 360: 90, 1440: 365}
# Our last reading older than this (before the end asked for, or now) means
# the sensor is no longer collected; later data comes from PurpleAir.
STALE_AFTER = timedelta(minutes=30)
ID_COLUMNS = ["sensor_index", "sensor_name", "latitude", "longitude", "timestamp_utc", "timestamp_local"]


def progress(message):
    print(message, file=sys.stderr, flush=True)


# --------------------------------------------------------------------- HTTP

class HttpError(Exception):
    def __init__(self, status, body):
        super().__init__(f"HTTP {status}: {body[:300]}")
        self.status = status
        self.body = body


RETRY_STATUSES = (429, 500, 502, 503, 504)


def open_url(method, url, headers=None, body=None, timeout=300, retries=4):
    """An open response (file-like), retried while the server is busy or unreachable."""
    data = None if body is None else json.dumps(body).encode("utf-8")
    all_headers = {"User-Agent": USER_AGENT, "Accept": "*/*", **(headers or {})}
    if data is not None:
        all_headers["Content-Type"] = "application/json"
    for attempt in range(retries + 1):
        request = urllib.request.Request(url, data=data, method=method, headers=all_headers)
        try:
            return urllib.request.urlopen(request, timeout=timeout)
        except urllib.error.HTTPError as e:
            text = e.read().decode("utf-8", "replace")
            if e.code in RETRY_STATUSES and attempt < retries:
                wait = int(e.headers.get("Retry-After") or 0) or 3 * 2 ** attempt
                progress(f"  busy (HTTP {e.code}), trying again in {min(wait, 300)} s")
                time.sleep(min(wait, 300))
                continue
            raise HttpError(e.code, text)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            if attempt < retries:
                progress(f"  no answer ({e}), trying again")
                time.sleep(3 * 2 ** attempt)
                continue
            raise HttpError(0, str(e))


def http_json(method, url, headers=None, body=None):
    with open_url(method, url, headers, body) as response:
        raw = response.read()
    return json.loads(raw.decode("utf-8")) if raw else None


# -------------------------------------------- values (same formulas as the server)

def f_to_c(f):
    return None if f is None else (f - 32) * 5 / 9


def temp_est(f):
    c = f_to_c(f)
    return None if c is None else 1.0227 * c - 4.80506


def hum_est(h):
    return None if h is None else min(100.0, max(0.0, 1.4498 * h + 7.022))


_AQI_BREAKPOINTS = (
    (0.0, 9.0, 0, 50), (9.1, 35.4, 51, 100), (35.5, 55.4, 101, 150),
    (55.5, 125.4, 151, 200), (125.5, 225.4, 201, 300), (225.5, 325.4, 301, 500),
)


def aqi(pm):
    """US EPA AQI (2024 breakpoints) for a PM2.5 concentration."""
    if pm is None or pm < 0:
        return None
    pm = math.floor(pm * 10 + 0.5) / 10
    if pm > 325.4:
        return 500
    for c_low, c_high, i_low, i_high in _AQI_BREAKPOINTS:
        if c_low <= pm <= c_high:
            return math.floor((i_high - i_low) / (c_high - c_low) * (pm - c_low) + i_low + 0.5)
    return None


def epa(pa, rh):
    """US EPA correction for PurpleAir (Barkjohn et al. 2021) of CF=1 PM2.5."""
    if pa is None or rh is None or pa < 0:
        return None
    if pa < 30:
        v = 0.524 * pa - 0.0862 * rh + 5.75
    elif pa < 50:
        f = pa / 20.0 - 3.0 / 2.0
        v = (0.786 * f + 0.524 * (1 - f)) * pa - 0.0862 * rh + 5.75
    elif pa < 210:
        v = 0.786 * pa - 0.0862 * rh + 5.75
    elif pa < 260:
        f = pa / 50.0 - 21.0 / 5.0
        v = ((0.69 * f + 0.786 * (1 - f)) * pa - 0.0862 * rh * (1 - f)
             + 2.966 * f + 5.75 * (1 - f) + 8.84e-4 * pa ** 2 * f)
    else:
        v = 2.966 + 0.69 * pa + 8.84e-4 * pa ** 2
    return max(v, 0.0)


TRANSFORMS = {
    None: lambda x: x,
    "f_to_c": f_to_c,
    "temp_est": temp_est,
    "hum_est": hum_est,
    "aqi": aqi,
    "epa": epa,
}


def _round(v):
    return round(v, 3) if isinstance(v, float) else v


# ------------------------------------------------------------------ planning

def parse_time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


def utc_text(t):
    return t.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def floor_to(t, minutes):
    if minutes <= 0:
        return t
    step = minutes * 60
    return datetime.fromtimestamp(int(t.timestamp()) // step * step, tz=timezone.utc)


def ceil_to(t, minutes):
    floored = floor_to(t, minutes)
    return floored if floored == t or minutes <= 0 else floored + timedelta(minutes=minutes)


def plan(sensors, periods, start, end, average, extra_fields, now):
    """
    Which sensors to export from our database, and which (sensor, start, end)
    periods to fetch from PurpleAir.

    periods: {sensor_index: [(first, last), ...]}, the stretches our database
    holds within [start, end), oldest first. Everything around and between
    them comes from PurpleAir, with the edges moved to whole averaging
    intervals so no interval appears twice. If a PurpleAir column we don't
    store was asked for, every sensor comes from PurpleAir.
    """
    ours, purpleair = [], []
    stop = min(end, now)
    for index in sensors:
        held = periods.get(index) or []
        if extra_fields or not held:
            purpleair.append((index, start, end))
            continue
        ours.append(index)
        cursor, after_ours = start, False
        for first, last in held:
            if first > cursor:
                gap_start = ceil_to(cursor, average) if after_ours else cursor
                purpleair.append((index, gap_start, floor_to(first, average)))
            cursor, after_ours = max(cursor, last + timedelta(seconds=1)), True
        if held[-1][1] + STALE_AFTER < stop:
            purpleair.append((index, ceil_to(cursor, average), end))
    return ours, [(i, s, e) for i, s, e in purpleair if e > s]


# ------------------------------------------------------- our database (API)

class OurApi:
    def __init__(self, base):
        self.base = base.rstrip("/")
        self.token = None

    def _headers(self):
        return {"Authorization": f"Bearer {self.token}"} if self.token else {}

    def login(self, email, password):
        answer = http_json("POST", f"{self.base}/auth/login", body={"email": email, "password": password})
        self.token = answer["access_token"]

    def logout(self):
        if self.token:
            try:
                http_json("POST", f"{self.base}/auth/logout", headers=self._headers())
            except HttpError:
                pass
            self.token = None

    def get(self, path, **params):
        query = urllib.parse.urlencode({k: v for k, v in params.items() if v is not None})
        return http_json("GET", f"{self.base}{path}?{query}", headers=self._headers())

    def export_lines(self, **params):
        """The export as CSV lines (without the BOM and '#' lines), streamed."""
        query = urllib.parse.urlencode({**params, "format": "csv", "comments": "false"})
        response = open_url("GET", f"{self.base}/research/export?{query}", headers=self._headers())
        return io.TextIOWrapper(response, encoding="utf-8-sig", newline="")


# ------------------------------------------------------------------ PurpleAir

class PurpleAir:
    def __init__(self, key, base=PURPLEAIR_API):
        self.key = key
        self.base = base

    def _get(self, path, **params):
        query = urllib.parse.urlencode(params)
        return http_json("GET", f"{self.base}{path}?{query}", headers={"X-API-Key": self.key})

    def sensor_info(self, index):
        try:
            s = self._get(f"/sensors/{index}", fields="name,latitude,longitude")["sensor"]
            return s.get("name"), s.get("latitude"), s.get("longitude")
        except (HttpError, KeyError, TypeError):
            return None, None, None

    def history(self, index, start, end, average, fields):
        """Rows {field: value, "time_stamp": unix seconds} for [start, end), oldest first."""
        window = timedelta(days=PA_WINDOW_DAYS[average])
        t = start
        while t < end:
            stop = min(end, t + window)
            try:
                answer = self._get(
                    f"/sensors/{index}/history",
                    start_timestamp=int(t.timestamp()),
                    end_timestamp=int(stop.timestamp()),
                    average=average,
                    fields=",".join(fields),
                )
            except HttpError as e:
                # A period too long for this average: try half as long.
                if e.status == 400 and window > timedelta(hours=2):
                    window = window / 2
                    continue
                raise
            names = answer.get("fields", [])
            rows = [dict(zip(names, values)) for values in answer.get("data", [])]
            rows.sort(key=lambda r: r.get("time_stamp", 0))
            for row in rows:
                ts = row.get("time_stamp")
                if ts is not None and int(t.timestamp()) <= ts < int(stop.timestamp()):
                    yield row
            t = stop


def purpleair_fields(fields, catalog, extra):
    needed = []
    for name in fields:
        needed.extend(catalog[name]["purpleair"])
    needed.extend(extra)
    return list(dict.fromkeys(needed))


def purpleair_row(index, info, raw, fields, catalog, extra, zone):
    t = datetime.fromtimestamp(raw["time_stamp"], tz=timezone.utc)
    out = [index, info[0], info[1], info[2], utc_text(t), t.astimezone(zone).isoformat() if zone else ""]
    for name in fields:
        spec = catalog[name]
        if not spec["purpleair"]:
            out.append(None)  # exists only in our database
            continue
        inputs = [raw.get(f) for f in spec["purpleair"]]
        value = None if any(v is None for v in inputs) else TRANSFORMS[spec["transform"]](*inputs)
        out.append(_round(value))
    out.extend(_round(raw.get(f)) for f in extra)
    out.extend(["", "purpleair"])
    return out


# --------------------------------------------------------------------- main

def local_zone(name):
    try:
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except Exception:
        return None


def header_lines(config, ours, purpleair_jobs):
    lines = [
        "Air Quality Monitor - download script",
        f"Generated: {utc_text(datetime.now(timezone.utc))}",
        f"Sensors (PurpleAir index): {', '.join(map(str, config['sensors']))}",
        f"Period: {config['start']} to {config['end']} (end not included); averaging: {config['bucket']}",
        f"Times: timestamp_utc in UTC; timestamp_local in {config['tz']}",
        f"From our database (source=our_database): {', '.join(map(str, ours)) or 'none'}",
        "From PurpleAir with your key (source=purpleair): "
        + (", ".join(f"{i} {utc_text(s)}..{utc_text(e)}" for i, s, e in purpleair_jobs) or "none"),
        "PurpleAir averages are PurpleAir's own, aligned to UTC; our averages leave out readings judged "
        "offline or unreliable and are aligned to local midnight. n = readings averaged (ours only).",
        "Columns are described at " + config["api_url"] + "/research/fields",
        "Data: PurpleAir community sensors (purpleair.com). Please credit PurpleAir and the "
        "Air Quality Monitor project when you publish.",
    ]
    return [f"# {line}" for line in lines]


def main(argv=None, config=None, now=None):
    config = config or CONFIG
    if not config:
        print("This script has no selection in it. Download it from the app (Research tab).")
        return 2
    default_out = f"air_quality_{config['start'][:10]}_{config['end'][:10]}_{config['bucket']}.csv"
    parser = argparse.ArgumentParser(description="Download the air quality data chosen in the app.")
    parser.add_argument("--out", default=default_out, help=f"output CSV file (default {default_out})")
    parser.add_argument("--email", help="your Air Quality Monitor login email")
    args = parser.parse_args(argv)

    start, end = parse_time(config["start"]), parse_time(config["end"])
    now = now or datetime.now(timezone.utc)
    fields, extra = config["fields"], config["extra_fields"]

    api = OurApi(config["api_url"])
    email = args.email or input("Air Quality Monitor email: ").strip()
    password = getpass.getpass("Password: ")
    try:
        api.login(email, password)
        described = api.get("/research/fields")
        catalog = {f["name"]: f for f in described["fields"]}
        average = described["buckets"][config["bucket"]]
        known = api.get("/research/sensors")
        # Names and positions we already hold need no PurpleAir call.
        info = {s["sensor_index"]: (s["name"], s["latitude"], s["longitude"]) for s in known}
        held = api.get("/research/coverage", sensors=",".join(map(str, config["sensors"])),
                       start=config["start"], end=config["end"], tz=config["tz"])["sensors"]
        periods = {int(i): [(parse_time(a), parse_time(b)) for a, b in spans] for i, spans in held.items()}
        ours, jobs = plan(config["sensors"], periods, start, end, average, extra, now)
        progress(f"From our database: {len(ours)} sensor(s). From PurpleAir: {len(jobs)} period(s).")

        zone = local_zone(config["tz"])
        if jobs and zone is None:
            print("Time zone data is missing. Run:  pip install tzdata   and start again.")
            return 1

        key = None
        if jobs:
            key = os.environ.get("PURPLEAIR_API_KEY") or getpass.getpass(
                "PurpleAir API key (sent only to PurpleAir): "
            ).strip()
            if not key:
                print("A PurpleAir API key is needed for the data we don't hold.")
                return 1

        columns = [*ID_COLUMNS, *fields, *extra, "n", "source"]
        counts = {"our_database": 0, "purpleair": 0}
        with open(args.out, "w", encoding="utf-8-sig", newline="") as out:
            out.write("\n".join(header_lines(config, ours, jobs)) + "\n")
            writer = csv.writer(out)
            writer.writerow(columns)

            if ours:
                progress("Downloading from our database...")
                reader = csv.reader(api.export_lines(
                    sensors=",".join(map(str, ours)), start=config["start"], end=config["end"],
                    bucket=config["bucket"], fields=",".join(fields), tz=config["tz"],
                ))
                header = next(reader)
                position = {name: i for i, name in enumerate(header)}
                for row in reader:
                    writer.writerow([row[position[c]] if c in position else "" for c in columns])
                    counts["our_database"] += 1
                    if counts["our_database"] % 50000 == 0:
                        progress(f"  {counts['our_database']} rows")

            if jobs:
                purple = PurpleAir(key)
                pa_fields = purpleair_fields(fields, catalog, extra)
                for n, (index, s, e) in enumerate(jobs, 1):
                    progress(f"PurpleAir {n}/{len(jobs)}: sensor {index}, {utc_text(s)} to {utc_text(e)}")
                    if index not in info:
                        info[index] = purple.sensor_info(index)
                    for raw in purple.history(index, s, e, average, pa_fields):
                        writer.writerow(purpleair_row(index, info[index], raw, fields, catalog, extra, zone))
                        counts["purpleair"] += 1
    except HttpError as e:
        if e.status == 401:
            print("Login failed or expired: check your email and password.")
        elif e.status == 429:
            print("Too many downloads for now; try again in an hour.")
        else:
            print(f"Download failed: {e}")
        return 1
    finally:
        api.logout()

    print(f"Saved {args.out}: {counts['our_database']} rows from our database, "
          f"{counts['purpleair']} from PurpleAir.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
