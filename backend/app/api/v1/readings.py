from typing import List, Annotated, Optional
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from uuid import UUID
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel, Field

from app.core.database import get_session
from app.dependencies import get_reading_repository
from app.models.polling import PollingBox
from app.models.sensor import Sensor
from app.services import aggregation
from app.repositories.reading import ReadingRepository, DEFAULT_LIMIT, MAX_LIMIT, serialize_reading
from app.schemas.reading import ReadingRead, ReadingCreate
from app.api.v1.auth import get_current_researcher
from app.models.user import User

router = APIRouter()


# =============================================================================
# PAGINATION RESPONSE SCHEMA
# =============================================================================

class PaginatedReadings(BaseModel):
    """
    Paginated response for readings.
    
    Includes metadata for frontend pagination controls.
    """
    items: List[dict] = Field(..., description="Readings in the same shape as the live sensor list (10-minute PM2.5, estimated ambient temperature/humidity)")
    total: int = Field(..., description="Total number of matching readings")
    limit: int = Field(..., description="Max items per page")
    offset: int = Field(..., description="Number of items skipped")
    has_more: bool = Field(..., description="Whether more items exist")


# =============================================================================
# ENDPOINTS
# =============================================================================

@router.post("/", response_model=ReadingRead, status_code=status.HTTP_201_CREATED)
async def create_reading(
    reading_data: ReadingCreate,
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)],
    current_user: User = Depends(get_current_researcher)
):
    """
    Create a single reading for a sensor (researcher only).

    **Authentication Required:** Researcher role

    **Request Body:**
    - `sensor_id`: UUID of the sensor
    - `timestamp`: ISO 8601 datetime (e.g., "2024-01-01T12:00:00Z")
    - `pm2_5`, `temperature_c`, etc.: Optional air quality/weather fields

    **Note:** AQI values are calculated automatically if pm2_5 is provided.
    """
    reading = await repo.create(reading_data)
    return reading


@router.post("/bulk", status_code=status.HTTP_201_CREATED)
async def create_readings_bulk(
    readings_data: List[ReadingCreate],
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)],
    current_user: User = Depends(get_current_researcher)
):
    """
    Bulk create multiple readings at once (researcher only).

    **Authentication Required:** Researcher role

    **Use Case:** CSV ingestion, batch sensor data imports

    **Request Body:** Array of reading objects

    **Performance:** Much more efficient than creating readings one-by-one.
    """
    if not readings_data:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one reading is required"
        )
    inserted = await repo.create_bulk(readings_data)
    return {"inserted": inserted, "skipped_duplicates": len(readings_data) - inserted}


# =============================================================================
# AVERAGED HISTORY (graphs and table)
# =============================================================================

# Fields anyone may request. Researcher-only fields are added in a later phase.
PUBLIC_AGGREGATE_FIELDS = (
    "aqi", "pm2_5", "pm10_0", "pm1_0", "temperature_c", "humidity", "pressure",
)
MAX_SENSORS_PER_REQUEST = 40


@router.get("/aggregate")
async def get_aggregated_readings(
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
    return {
        "start": start.isoformat(),
        "end": end.isoformat(),
        "bucket": chosen,
        "tz": tz,
        "fields": wanted,
        "series": series,
    }


@router.get("/sensor/{sensor_id}", response_model=PaginatedReadings)
async def get_readings_for_sensor(
    sensor_id: UUID,
    start_time: datetime = Query(..., examples=["2024-01-01T00:00:00Z"]),
    end_time: datetime = Query(..., examples=["2024-01-31T23:59:59Z"]),
    limit: int = Query(
        default=DEFAULT_LIMIT,
        ge=1,
        le=MAX_LIMIT,
        description=f"Max items to return (default: {DEFAULT_LIMIT}, max: {MAX_LIMIT})"
    ),
    offset: int = Query(
        default=0,
        ge=0,
        description="Number of items to skip for pagination"
    ),
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)] = None
):
    """
    Get readings for a sensor within a time range (paginated).
    
    **Query Parameters:**
    - `start_time`: Start of time range (ISO 8601)
    - `end_time`: End of time range (ISO 8601)
    - `limit`: Max items per page (default: 100, max: 1000)
    - `offset`: Items to skip (for pagination)
    
    **Returns:** Paginated response with readings and metadata
    
    **Includes AQI:** Each reading includes `aqi_value`, `aqi_category`, `aqi_color`
    for map display.
    """
    if repo is None:
        repo = get_reading_repository
    
    # Get readings and total count
    readings = await repo.get_for_sensor(
        sensor_id, start_time, end_time, limit, offset
    )
    total = await repo.count_for_sensor(sensor_id, start_time, end_time)
    
    return PaginatedReadings(
        items=[serialize_reading(r, check_age=False) for r in readings],
        total=total,
        limit=limit,
        offset=offset,
        has_more=(offset + len(readings)) < total,
    )


@router.get("/sensor/{sensor_id}/latest")
async def get_latest_reading_for_sensor(
    sensor_id: UUID,
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)]
):
    """
    Get the most recent reading for a sensor.
    
    **Use Case:** Display current AQI for a sensor on the map.
    
    **Returns:** Single reading or null if no readings exist.
    
    **Includes AQI:** Response includes `aqi_value`, `aqi_category`, `aqi_color`.
    """
    reading = await repo.get_latest_for_sensor(sensor_id)
    return serialize_reading(reading) if reading else None


@router.get("/latest")
async def get_latest_readings_for_all_sensors(
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)]
):
    """
    Get the most recent reading for ALL sensors.
    
    **Use Case:** Map display - show current AQI for all sensors in one request.
    
    **Returns:** List of readings (one per sensor)
    
    **Includes AQI:** Each reading includes `aqi_value`, `aqi_category`, `aqi_color`.
    
    **Performance:** Optimized query with window function. Consider caching
    if you have many sensors.
    """
    readings = await repo.get_latest_for_all_sensors()
    return [serialize_reading(r) for r in readings]
