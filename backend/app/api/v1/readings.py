from typing import List, Annotated, Optional
from uuid import UUID
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field

from app.dependencies import get_reading_repository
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
