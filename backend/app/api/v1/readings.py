from typing import List, Annotated
from uuid import UUID
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Query, status
from app.dependencies import get_reading_repository
from app.repositories.reading import ReadingRepository
from app.schemas.reading import ReadingRead, ReadingCreate

router = APIRouter()


@router.post("/", response_model=ReadingRead, status_code=status.HTTP_201_CREATED)
async def create_reading(
    reading_data: ReadingCreate,
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)]
):
    """
    Create a single reading for a sensor.
    
    **Request Body:**
    - `sensor_id`: UUID of the sensor
    - `timestamp`: ISO 8601 datetime (e.g., "2024-01-01T12:00:00Z")
    - `pm2_5`, `temperature_c`, etc.: Optional air quality/weather fields
    """
    reading = await repo.create(reading_data)
    return reading


@router.post("/bulk", response_model=List[ReadingRead], status_code=status.HTTP_201_CREATED)
async def create_readings_bulk(
    readings_data: List[ReadingCreate],
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)]
):
    """
    Bulk create multiple readings at once.
    
    **Use Case:** CSV ingestion, batch sensor data imports
    
    **Request Body:** Array of reading objects
    
    **Performance:** Much more efficient than creating readings one-by-one.
    """
    if not readings_data:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one reading is required"
        )
    readings = await repo.create_bulk(readings_data)
    return readings


@router.get("/sensor/{sensor_id}", response_model=List[ReadingRead])
async def get_readings_for_sensor(
    sensor_id: UUID,
    start_time: datetime = Query(..., examples=["2024-01-01T00:00:00Z"]),
    end_time: datetime = Query(..., examples=["2024-01-31T23:59:59Z"]),
    repo: Annotated[ReadingRepository, Depends(get_reading_repository)] = None
):
    """
    Get all readings for a specific sensor within a time range.
    
    **Query Parameters:**
    - `start_time`: Start of time range (ISO 8601)
    - `end_time`: End of time range (ISO 8601)
    
    **Returns:** List of readings ordered by timestamp (ascending)
    """
    if repo is None:
        repo = get_reading_repository
    
    readings = await repo.get_for_sensor(sensor_id, start_time, end_time)
    return readings
