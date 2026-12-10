"""
Researcher exports: readings of chosen sensors, columns and dates, raw or
averaged, streamed as CSV or JSON so a year of every sensor never sits in
memory.

Rows go sensor by sensor (by PurpleAir index), oldest first. Every row has the
sensor's PurpleAir index, name and position, the time in UTC and in the chosen
time zone, the requested fields, "n" (how many readings were averaged; 1 for
raw) and "source".
"""

import csv
import io
import json
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import AsyncIterator, Iterable, List, Optional, Sequence
from zoneinfo import ZoneInfo

from sqlalchemy import func, literal, select

from app.models.reading import Reading
from app.models.sensor import Sensor
from app.repositories.reading import USABLE_FOR_AVERAGES, bucket_start_expr
from app.services.aqi import calculate_aqi_epa
from app.services.research_fields import GROUPS, ResearchField

SOURCE = "our_database"
ROUND_DIGITS = 3
STREAM_BATCH = 2000

ID_COLUMNS = ["sensor_index", "sensor_name", "latitude", "longitude", "timestamp_utc", "timestamp_local"]


@dataclass
class ExportRequest:
    sensors: Sequence[Sensor]  # in output order
    start: datetime
    end: datetime
    bucket: str
    tz: str
    fields: List[ResearchField]

    @property
    def columns(self) -> List[str]:
        return [*ID_COLUMNS, *(f.name for f in self.fields), "n", "source"]


def _aqi(pm2_5) -> Optional[int]:
    return None if pm2_5 is None else calculate_aqi_epa(float(pm2_5))[0]


def _value(v):
    if isinstance(v, float):
        return round(v, ROUND_DIGITS)
    if hasattr(v, "__float__") and not isinstance(v, (int, bool)):
        return round(float(v), ROUND_DIGITS)  # Decimal from avg()
    return v


def _utc(t: datetime) -> str:
    return t.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def _statement(req: ExportRequest, sensor_id):
    """One sensor's rows: (time, *values for the stored columns, n)."""
    stored = [f for f in req.fields if f.column]
    need_pm25 = any(f.transform == "aqi" for f in req.fields) and not any(
        f.column == "pm2_5" for f in stored
    )
    window = (
        Reading.sensor_id == sensor_id,
        Reading.timestamp >= req.start,
        Reading.timestamp < req.end,
    )
    columns = [getattr(Reading, f.column) for f in stored]
    if need_pm25:
        columns.append(Reading.pm2_5)
    if req.bucket == "raw":
        return (
            select(Reading.timestamp, *columns, literal(1))
            .where(*window)
            .order_by(Reading.timestamp)
        )
    start = bucket_start_expr(req.bucket, req.tz).label("bucket_start")
    return (
        select(start, *(func.avg(c) for c in columns), func.count())
        .where(*window, USABLE_FOR_AVERAGES)
        .group_by(start)
        .order_by(start)
    )


async def iter_rows(session_factory, req: ExportRequest) -> AsyncIterator[list]:
    """Every output row, as a list matching req.columns."""
    zone = ZoneInfo(req.tz)
    stored = [f for f in req.fields if f.column]
    pm25_index = next((i for i, f in enumerate(stored) if f.column == "pm2_5"), len(stored))
    async with session_factory() as session:
        for sensor in req.sensors:
            ident = [
                sensor.provider_sensor_id,
                sensor.display_name or sensor.name,
                sensor.lat,
                sensor.lon,
            ]
            stmt = _statement(req, sensor.id).execution_options(yield_per=STREAM_BATCH)
            result = await session.stream(stmt)
            async for row in result:
                t, values, n = row[0], row[1:-1], row[-1]
                by_field = dict(zip((f.name for f in stored), values))
                out = [*ident, _utc(t), t.astimezone(zone).isoformat()]
                for f in req.fields:
                    if f.transform == "aqi" and not f.column:
                        pm = values[pm25_index] if pm25_index < len(values) else None
                        out.append(_aqi(pm))
                    else:
                        out.append(_value(by_field[f.name]))
                out.append(int(n))
                out.append(SOURCE)
                yield out


# ------------------------------------------------------------------ formats

def header_lines(req: ExportRequest, organization: str, generated: datetime) -> List[str]:
    """The '# ...' lines above the CSV table (units, method, attribution)."""
    indexes = ", ".join(str(s.provider_sensor_id) for s in req.sensors)
    if req.bucket == "raw":
        averaging = "none (every stored reading, about one every 5 minutes)"
    else:
        averaging = (
            f"{req.bucket} means, labelled with the start of each interval, intervals aligned to "
            f"midnight in {req.tz}; readings judged offline or unreliable are left out; "
            "n = readings averaged; aqi is computed from the mean PM2.5"
        )
    lines = [
        "Air Quality Monitor - research export",
        f"Generated: {_utc(generated)}",
        f"Sensors (PurpleAir index): {indexes}",
        f"Period: {_utc(req.start)} to {_utc(req.end)} (end not included)",
        f"Averaging: {averaging}",
        f"Times: timestamp_utc in UTC; timestamp_local in {req.tz}",
        "Units: " + "; ".join(f"{f.name} {f.unit}" if f.unit else f.name for f in req.fields),
        "Data: PurpleAir community sensors (purpleair.com), collected and processed by "
        f"{organization}. Please credit both when you publish.",
        "Columns are described at /api/v1/research/fields.",
    ]
    return [f"# {line}" for line in lines]


def _csv_chunk(rows: Iterable[list]) -> str:
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")
    for r in rows:
        writer.writerow(["" if v is None else v for v in r])
    return buf.getvalue()


async def csv_stream(session_factory, req: ExportRequest, organization: str,
                     comments: bool = True) -> AsyncIterator[bytes]:
    head = "﻿"  # BOM: Excel then reads the file as UTF-8 (Hebrew names, µ, °)
    if comments:
        head += "\n".join(header_lines(req, organization, datetime.now(timezone.utc))) + "\n"
    head += _csv_chunk([req.columns])
    yield head.encode("utf-8")
    batch: list = []
    async for row in iter_rows(session_factory, req):
        batch.append(row)
        if len(batch) >= STREAM_BATCH:
            yield _csv_chunk(batch).encode("utf-8")
            batch = []
    if batch:
        yield _csv_chunk(batch).encode("utf-8")


def meta(req: ExportRequest, organization: str) -> dict:
    return {
        "generated": _utc(datetime.now(timezone.utc)),
        "start": _utc(req.start),
        "end": _utc(req.end),
        "bucket": req.bucket,
        "tz": req.tz,
        "sensors": [s.provider_sensor_id for s in req.sensors],
        "fields": [f.public() for f in req.fields],
        "groups": GROUPS,
        "attribution": f"PurpleAir community sensors (purpleair.com), collected and processed by {organization}",
    }


async def json_stream(session_factory, req: ExportRequest, organization: str) -> AsyncIterator[bytes]:
    yield (
        '{"meta":' + json.dumps(meta(req, organization), ensure_ascii=False)
        + ',"columns":' + json.dumps(req.columns) + ',"rows":['
    ).encode("utf-8")
    first = True
    async for row in iter_rows(session_factory, req):
        yield (("" if first else ",") + json.dumps(row, ensure_ascii=False)).encode("utf-8")
        first = False
    yield b"]}"
