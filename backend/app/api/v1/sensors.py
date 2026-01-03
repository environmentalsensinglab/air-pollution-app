from typing import List, Annotated
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, status
from app.dependencies import get_sensor_repository
from app.repositories.sensor import SensorRepository
from app.schemas.sensor import SensorRead

router = APIRouter()


@router.get("/", response_model=List[SensorRead])
async def get_all_sensors(
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
):
    """
    Retrieve all sensors.
    """
    sensors = await repo.get_all()
    return sensors


@router.get("/{sensor_id}", response_model=SensorRead)
async def get_sensor_by_id(
    sensor_id: UUID,
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
):
    """
    Retrieve a single sensor by its ID.
    """
    sensor = await repo.get_by_id(sensor_id)
    if sensor is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Sensor not found",
        )
    return sensor
