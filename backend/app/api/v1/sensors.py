from typing import List, Annotated
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, status
from app.dependencies import get_sensor_repository
from app.repositories.sensor import SensorRepository
from app.schemas.sensor import SensorRead
from app.core.cache import get_or_set, CacheKeys

router = APIRouter()


@router.get("/", response_model=List[SensorRead])
async def get_all_sensors(
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
):
    """
    Retrieve all public sensors (not hidden, inside an active polling box).
    """
    visible = await repo.visible_ids()
    return [s for s in await repo.get_all() if s.id in visible]


@router.get("/with-readings", response_model=List[dict])
async def get_all_sensors_with_readings(
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
):
    """
    Retrieve all sensors with their latest reading data embedded.

    **Use Case:** Mobile app home screen - display current AQI for all sensors in one request.

    **Returns:** List of sensors with latest_reading field containing current PM2.5 and AQI.

    **Performance:** Optimized for mobile - single request gets all data needed for display.
    Backed by a read-through Redis cache (invalidated right after each PurpleAir
    poll cycle) so repeated requests between polls hit Redis instead of the DB.
    """
    return await get_or_set(
        CacheKeys.SENSORS_LIST,
        lambda: repo.get_all_with_latest_readings(),
    )


@router.get("/{sensor_id}", response_model=SensorRead)
async def get_sensor_by_id(
    sensor_id: UUID,
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
):
    """
    Retrieve a single public sensor by its ID. Hidden sensors, and sensors
    outside every active polling box, are reported as not found.
    """
    sensor = await repo.get_by_id(sensor_id)
    if sensor is None or sensor.id not in await repo.visible_ids():
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Sensor not found",
        )
    return sensor
