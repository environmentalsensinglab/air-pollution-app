"""
Researcher data: the field catalog, sensors with their coverage, a preview,
streamed CSV/JSON exports and a ready-to-run download script.

Researchers and administrators only. Researchers see every sensor in the
database, including ones hidden from the public map. Sensors are named by
their PurpleAir index (the number in a map.purpleair.com link), which is the
same everywhere. Exports are rate limited per account and written to the
activity log.
"""

import re
from contextlib import aclosing
from datetime import date, datetime, time, timezone
from typing import Annotated, List, Optional
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import Response, StreamingResponse
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import rate_limit
from app.core.config import settings
from app.core.database import get_session, get_session_factory
from app.dependencies import require_researcher
from app.models.polling import PollingBox
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.models.user import User
from app.services import accounts, research_export, research_script
from app.services.research_fields import FIELDS, GROUPS, RESEARCH_BUCKETS, resolve

router = APIRouter()

Db = Annotated[AsyncSession, Depends(get_session)]
Researcher = Annotated[User, Depends(require_researcher)]

MAX_SENSORS = 300
PREVIEW_MAX_ROWS = 2000


# ------------------------------------------------------------------ helpers

def _zone(tz: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz)
    except (ZoneInfoNotFoundError, ValueError):
        raise HTTPException(422, f"Unknown time zone: {tz}")


def _when(value: str, zone: ZoneInfo, name: str) -> datetime:
    """ISO date or date-time; without an offset it is read in [zone]."""
    try:
        if len(value) == 10:
            parsed = datetime.combine(date.fromisoformat(value), time())
        else:
            parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        raise HTTPException(422, f"{name} must be a date (2026-01-31) or an ISO date-time")
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=zone)


def _indexes(raw: Optional[str]) -> List[int]:
    if not raw:
        return []
    try:
        values = [int(x) for x in raw.replace(" ", "").split(",") if x]
    except ValueError:
        raise HTTPException(422, "sensors must be comma-separated PurpleAir sensor indexes")
    return list(dict.fromkeys(values))


class Selection:
    """Validated query parameters shared by preview, export and script."""

    def __init__(
        self,
        start: str = Query(..., description="First day or moment (ISO). Without an offset: in tz"),
        end: str = Query(..., description="End, not included (ISO). Without an offset: in tz"),
        sensors: Optional[str] = Query(None, description="Comma-separated PurpleAir sensor indexes"),
        box_id: Optional[UUID] = Query(None, description="Add every sensor inside this polling area"),
        bucket: str = Query("1h", description="raw, 10m, 30m, 1h, 6h or 1d"),
        fields: Optional[str] = Query(None, description="Comma-separated field names (default: the main ones)"),
        tz: str = Query("Asia/Jerusalem", description="Time zone for local times and day boundaries"),
    ):
        zone = _zone(tz)
        self.tz = tz
        self.start = _when(start, zone, "start")
        self.end = _when(end, zone, "end")
        if self.end <= self.start:
            raise HTTPException(422, "end must be after start")
        if bucket not in RESEARCH_BUCKETS:
            raise HTTPException(422, f"bucket must be one of {', '.join(RESEARCH_BUCKETS)}")
        self.bucket = bucket
        try:
            self.fields = resolve(fields, bucket)
        except ValueError as e:
            raise HTTPException(422, str(e))
        self.indexes = _indexes(sensors)
        self.box_id = box_id

    async def sensors(self, db: AsyncSession) -> List[Sensor]:
        """The requested sensors that are in our database, by index."""
        found: dict = {}
        if self.indexes:
            rows = (await db.execute(
                select(Sensor).where(Sensor.provider_sensor_id.in_(self.indexes))
            )).scalars().all()
            found.update({s.provider_sensor_id: s for s in rows})
            missing = [i for i in self.indexes if i not in found]
            if missing:
                raise HTTPException(
                    404,
                    "Not in our database: " + ", ".join(map(str, missing))
                    + ". The download script can fetch them from PurpleAir.",
                )
        if self.box_id is not None:
            box = await db.get(PollingBox, self.box_id)
            if box is None:
                raise HTTPException(404, "Unknown polling area")
            rows = (await db.execute(select(Sensor).where(
                Sensor.lat.between(box.south, box.north),
                Sensor.lon.between(box.west, box.east),
            ))).scalars().all()
            found.update({s.provider_sensor_id: s for s in rows})
        if not found:
            raise HTTPException(422, "Choose sensors (PurpleAir indexes) and/or a polling area")
        if len(found) > MAX_SENSORS:
            raise HTTPException(422, f"At most {MAX_SENSORS} sensors per export")
        return [found[i] for i in sorted(found)]

    async def request(self, db: AsyncSession) -> research_export.ExportRequest:
        return research_export.ExportRequest(
            sensors=await self.sensors(db), start=self.start, end=self.end,
            bucket=self.bucket, tz=self.tz, fields=self.fields,
        )

    def summary(self, sensor_count: int) -> dict:
        """For the activity log: the shape of the request, nothing personal."""
        return {
            "sensors": sensor_count,
            "days": round((self.end - self.start).total_seconds() / 86400, 2),
            "bucket": self.bucket,
            "fields": len(self.fields),
        }


Params = Annotated[Selection, Depends()]


# ---------------------------------------------------------------- endpoints

@router.get("/fields")
async def fields(_: Researcher):
    """Every exportable column: unit, meaning, and how PurpleAir provides it."""
    return {
        "fields": [f.public() for f in FIELDS],
        "groups": GROUPS,
        "buckets": RESEARCH_BUCKETS,
    }


@router.get("/sensors")
async def sensors(_: Researcher, db: Db):
    """
    Every sensor in our database with the first and last stored reading, so
    the app and the script know what we hold.
    """
    first = (
        select(Reading.timestamp).where(Reading.sensor_id == Sensor.id)
        .order_by(Reading.timestamp.asc()).limit(1).scalar_subquery()
    )
    last = (
        select(Reading.timestamp).where(Reading.sensor_id == Sensor.id)
        .order_by(Reading.timestamp.desc()).limit(1).scalar_subquery()
    )
    rows = (await db.execute(
        select(Sensor, first.label("first"), last.label("last")).order_by(Sensor.provider_sensor_id)
    )).all()
    return [
        {
            "sensor_index": s.provider_sensor_id,
            "name": s.display_name or s.name,
            "latitude": s.lat,
            "longitude": s.lon,
            "hidden": s.is_hidden,
            "first_reading": f.isoformat() if f else None,
            "last_reading": l.isoformat() if l else None,
        }
        for s, f, l in rows
    ]


# Readings further apart than this split a sensor's coverage into two periods.
COVERAGE_GAP_MINUTES = 30


@router.get("/coverage")
async def coverage(
    _: Researcher,
    db: Db,
    start: str = Query(...),
    end: str = Query(...),
    sensors: str = Query(..., description="Comma-separated PurpleAir sensor indexes"),
    tz: str = Query("Asia/Jerusalem"),
):
    """
    The periods we hold readings for, per sensor, within [start, end): a gap
    of more than 30 minutes between readings ends a period. Sensors we don't
    hold are left out. The download script fetches the rest from PurpleAir.
    """
    zone = _zone(tz)
    t0, t1 = _when(start, zone, "start"), _when(end, zone, "end")
    indexes = _indexes(sensors)[:MAX_SENSORS]
    rows = (await db.execute(text("""
        WITH r AS (
            SELECT s.provider_sensor_id AS idx, x.timestamp AS t,
                   lag(x.timestamp) OVER (PARTITION BY x.sensor_id ORDER BY x.timestamp) AS prev
            FROM readings x JOIN sensors s ON s.id = x.sensor_id
            WHERE s.provider_sensor_id = ANY(:idx) AND x.timestamp >= :t0 AND x.timestamp < :t1
        ), g AS (
            SELECT idx, t, sum(CASE WHEN prev IS NULL OR t - prev > make_interval(mins => :gap)
                                    THEN 1 ELSE 0 END) OVER (PARTITION BY idx ORDER BY t) AS island
            FROM r
        )
        SELECT idx, min(t), max(t) FROM g GROUP BY idx, island ORDER BY idx, min(t)
    """), {"idx": indexes, "t0": t0, "t1": t1, "gap": COVERAGE_GAP_MINUTES})).all()
    out: dict = {}
    for idx, first, last in rows:
        out.setdefault(str(idx), []).append([first.isoformat(), last.isoformat()])
    return {"gap_minutes": COVERAGE_GAP_MINUTES, "sensors": out}


@router.get("/readings")
async def preview(
    params: Params,
    _: Researcher,
    db: Db,
    factory: Annotated[object, Depends(get_session_factory)],
    limit: int = Query(200, ge=1, le=PREVIEW_MAX_ROWS),
):
    """The first [limit] rows of the export, as JSON (for a preview or a chart)."""
    req = await params.request(db)
    rows: list = []
    truncated = False
    async with aclosing(research_export.iter_rows(factory, req)) as stream:
        async for row in stream:
            if len(rows) >= limit:
                truncated = True
                break
            rows.append(row)
    return {"columns": req.columns, "rows": rows, "truncated": truncated}


@router.get("/export")
async def export(
    params: Params,
    user: Researcher,
    db: Db,
    factory: Annotated[object, Depends(get_session_factory)],
    format: str = Query("csv", pattern="^(csv|json)$"),
    comments: bool = Query(True, description="CSV only: the '# ...' lines with units and method"),
):
    """
    The whole selection as a file, streamed. Limited to
    20 exports per hour per account; each export is written to the activity log.
    """
    req = await params.request(db)
    await rate_limit.enforce(rate_limit.EXPORT_PER_USER, str(user.id))
    await accounts.audit(
        db, "research_export", actor=user.id,
        details={**params.summary(len(req.sensors)), "format": format},
    )
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M")
    name = f"air-quality-{params.bucket}-{stamp}.{format}"
    headers = {"Content-Disposition": f'attachment; filename="{name}"'}
    org = settings.organization_name
    if format == "json":
        return StreamingResponse(
            research_export.json_stream(factory, req, org),
            media_type="application/json", headers=headers,
        )
    return StreamingResponse(
        research_export.csv_stream(factory, req, org, comments=comments),
        media_type="text/csv; charset=utf-8", headers=headers,
    )


_PURPLEAIR_FIELD = re.compile(r"^[a-z0-9_.]{1,40}$")


@router.get("/script")
async def script(
    request: Request,
    user: Researcher,
    db: Db,
    start: str = Query(...),
    end: str = Query(...),
    sensors: str = Query(..., description="PurpleAir sensor indexes, ours or not"),
    bucket: str = Query("1h"),
    fields: Optional[str] = Query(None),
    extra_fields: Optional[str] = Query(
        None, description="PurpleAir history fields we don't store (e.g. voc), fetched from PurpleAir"
    ),
    tz: str = Query("Asia/Jerusalem"),
):
    """
    A Python script (standard library only) that downloads this selection:
    from our database where we hold everything asked for, otherwise straight
    from PurpleAir with the researcher's own API key (asked when it runs and
    never sent to us).
    """
    selection = Selection(start=start, end=end, sensors=sensors, box_id=None,
                          bucket=bucket, fields=fields, tz=tz)
    if not selection.indexes:
        raise HTTPException(422, "Choose at least one sensor")
    if len(selection.indexes) > MAX_SENSORS:
        raise HTTPException(422, f"At most {MAX_SENSORS} sensors")
    extras = [x.strip() for x in (extra_fields or "").split(",") if x.strip()]
    bad = [x for x in extras if not _PURPLEAIR_FIELD.match(x)]
    if bad or len(extras) > 20:
        raise HTTPException(422, "extra_fields must be up to 20 PurpleAir field names")

    api_url = str(request.base_url).rstrip("/") + "/api/v1"
    text = research_script.render(
        api_url=api_url,
        sensors=selection.indexes,
        start=selection.start,
        end=selection.end,
        bucket=selection.bucket,
        fields=[f.name for f in selection.fields],
        extra_fields=list(dict.fromkeys(extras)),
        tz=selection.tz,
    )
    await accounts.audit(db, "research_script", actor=user.id,
                         details=selection.summary(len(selection.indexes)))
    return Response(
        text, media_type="text/x-python; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="download_air_quality.py"'},
    )
