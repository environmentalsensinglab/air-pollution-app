from typing import List, Annotated, Optional
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from uuid import UUID
from datetime import datetime
import hashlib

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.cache import cache
from app.core.database import get_session
from app.core.http_cache import encode, json_response
from app.dependencies import get_reading_repository, get_visible_sensor_ids
from app.models.polling import PollingBox
from app.models.sensor import Sensor
from app.services import aggregation
from app.repositories.reading import ReadingRepository

router = APIRouter()


# =============================================================================
# AVERAGED HISTORY (graphs and table)
# =============================================================================

# Fields anyone may request. Researcher-only fields are added in a later phase.
PUBLIC_AGGREGATE_FIELDS = (
    "aqi", "pm2_5", "pm10_0", "pm1_0", "temperature_c", "humidity", "pressure",
)
MAX_SENSORS_PER_REQUEST = 40

# Hourly and daily averages are what the Home tab asks for each time it opens
# ("this hour on other days" over 30 days). Many visitors near the same place
# send the same request (the app rounds the range to whole hours), so the
# answer is kept briefly: no longer than one poll interval, so a new reading
# shows up in the current hour within minutes.
CACHED_BUCKETS = ("1h", "1d")
AGGREGATE_TTL_SECONDS = 300


def aggregate_cache_key(ids, start, end, bucket, tz, fields) -> str:
    raw = "|".join([
        ",".join(sorted(str(i) for i in ids)),
        start.isoformat(), end.isoformat(), bucket, tz, ",".join(fields),
    ])
    return "agg:v1:" + hashlib.blake2b(raw.encode(), digest_size=16).hexdigest()


@router.get("/aggregate")
async def get_aggregated_readings(
    request: Request,
    start: datetime = Query(..., description="Start of the range (ISO 8601, inclusive)"),
    end: datetime = Query(..., description="End of the range (ISO 8601, exclusive)"),
    sensor_ids: Optional[str] = Query(None, description="Comma-separated sensor ids"),
    box_id: Optional[UUID] = Query(None, description="All sensors inside this polling box"),
    bucket: Optional[str] = Query(
        None, description="raw, 5m, 10m, 30m, 1h or 1d. Default depends on the range length."
    ),
    tz: str = Query("Asia/Jerusalem", description="Time zone for daily buckets and alignment"),
    fields: Optional[str] = Query(None, description="Comma-separated subset of the public fields"),
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)] = None,
    session: Annotated[AsyncSession, Depends(get_session)] = None,
    visible: Annotated[set, Depends(get_visible_sensor_ids)] = None,
):
    """
    Readings averaged into time buckets, as column arrays per sensor.

    `aqi` is computed from the bucket's mean PM2.5 (never by averaging AQI
    values). Temperature and humidity are the estimated ambient values. Samples
    from sensors flagged offline or unreliable are left out. Each bucket is
    labelled with its start time; buckets without data are omitted.
    """
    if start.tzinfo is None or end.tzinfo is None:
        raise HTTPException(422, "start and end must include a time zone (e.g. ...Z)")
    if end <= start:
        raise HTTPException(422, "end must be after start")
    try:
        ZoneInfo(tz)
    except (ZoneInfoNotFoundError, ValueError):
        raise HTTPException(422, f"Unknown time zone: {tz}")

    chosen = bucket or aggregation.default_bucket(start, end)
    if chosen not in aggregation.BUCKETS:
        raise HTTPException(422, f"bucket must be one of {', '.join(aggregation.BUCKETS)}")

    wanted = list(PUBLIC_AGGREGATE_FIELDS)
    if fields:
        wanted = [f.strip() for f in fields.split(",") if f.strip()]
        unknown = [f for f in wanted if f not in PUBLIC_AGGREGATE_FIELDS]
        if unknown:
            raise HTTPException(422, f"Unknown or restricted fields: {', '.join(unknown)}")

    n = aggregation.expected_points(start, end, chosen)
    if n is not None and n > aggregation.MAX_POINTS_PER_SERIES:
        raise HTTPException(
            422,
            f"{chosen} averages over this range would give {n} points "
            f"(limit {aggregation.MAX_POINTS_PER_SERIES}). Use '{aggregation.coarsest_fitting_hint(start, end)}' "
            f"or a shorter range.",
        )

    ids: List[UUID] = []
    if sensor_ids:
        try:
            ids = [UUID(x.strip()) for x in sensor_ids.split(",") if x.strip()]
        except ValueError:
            raise HTTPException(422, "sensor_ids must be comma-separated UUIDs")
    if box_id is not None:
        box = await session.get(PollingBox, box_id)
        if box is None:
            raise HTTPException(404, "Unknown box")
        in_box = (await session.execute(
            select(Sensor.id).where(
                Sensor.is_hidden.is_(False),
                Sensor.lat.between(box.south, box.north),
                Sensor.lon.between(box.west, box.east),
            )
        )).scalars().all()
        ids = list({*ids, *in_box})
    if not ids:
        raise HTTPException(422, "Give sensor_ids and/or box_id")
    if len(ids) > MAX_SENSORS_PER_REQUEST:
        raise HTTPException(422, f"At most {MAX_SENSORS_PER_REQUEST} sensors per request")
    # Hidden sensors, and sensors outside every active box, are not public.
    ids = [i for i in ids if i in visible]
    if not ids:
        raise HTTPException(404, "No visible sensors in this request")

    key = None
    if chosen in CACHED_BUCKETS:
        key = aggregate_cache_key(ids, start, end, chosen, tz, wanted)
        stored = await cache.get(key)
        if isinstance(stored, str):
            return json_response(request, stored)

    rows = await repo.aggregate_for_sensors(ids, start, end, chosen, tz)

    series: dict = {}
    for sensor_id, t, pm25, pm10, pm1, temp, rh, pressure, count in rows:
        s = series.setdefault(str(sensor_id), {
            "t": [], "aqi": [], "pm2_5": [], "pm10_0": [], "pm1_0": [],
            "temperature_c": [], "humidity": [], "pressure": [], "n": [],
        })
        if len(s["t"]) >= aggregation.MAX_POINTS_PER_SERIES:
            raise HTTPException(
                422,
                f"This range has more than {aggregation.MAX_POINTS_PER_SERIES} readings per sensor "
                f"at '{chosen}'. Use a coarser average or a shorter range.",
            )
        s["t"].append(t.isoformat())
        s["aqi"].append(aggregation.aqi_of_mean(pm25))
        s["pm2_5"].append(aggregation.round_or_none(pm25))
        s["pm10_0"].append(aggregation.round_or_none(pm10))
        s["pm1_0"].append(aggregation.round_or_none(pm1))
        s["temperature_c"].append(aggregation.round_or_none(temp))
        s["humidity"].append(aggregation.round_or_none(rh))
        s["pressure"].append(aggregation.round_or_none(pressure))
        s["n"].append(int(count))

    keep = {"t", "n", *wanted}
    series = {sid: {k: v for k, v in cols.items() if k in keep} for sid, cols in series.items()}
    # Encoded directly: these are plain lists of numbers, and FastAPI's generic
    # encoder spent more time walking them than the query took.
    body = encode({
        "start": start.isoformat(),
        "end": end.isoformat(),
        "bucket": chosen,
        "tz": tz,
        "fields": wanted,
        "series": series,
    })
    if key is not None:
        await cache.set(key, body, AGGREGATE_TTL_SECONDS)
    return json_response(request, body)
