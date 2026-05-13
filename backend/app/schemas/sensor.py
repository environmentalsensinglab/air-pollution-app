from uuid import UUID
from typing import Optional, List
from pydantic import BaseModel, Field

class SensorBase(BaseModel):
    """
    Base schema for a sensor.
    """
    provider: str = Field(..., example="PurpleAir")
    provider_sensor_id: int = Field(..., example=307440)
    name: Optional[str] = Field(None, example="Central Park")
    lat: float = Field(..., ge=-90, le=90, example=40.785091)
    lon: float = Field(..., ge=-180, le=180, example=-73.968285)
    is_active: bool = Field(True, example=True)


class SensorCreate(SensorBase):
    """
    Schema for creating a new sensor.
    """
    pass


class SensorUpdate(BaseModel):
    """
    Schema for updating an existing sensor.
    All fields are optional.
    """
    provider: Optional[str] = Field(None, example="PurpleAir")
    provider_sensor_id: Optional[int] = Field(None, example=307440)
    name: Optional[str] = Field(None, example="Central Park South")
    lat: Optional[float] = Field(None, ge=-90, le=90, example=40.785091)
    lon: Optional[float] = Field(None, ge=-180, le=180, example=-73.968285)
    is_active: Optional[bool] = Field(None, example=False)


class SensorRead(SensorBase):
    """
    Schema for reading a sensor.
    Includes fields that are read-only.
    """
    id: UUID

    class Config:
        from_attributes = True


class SensorWithLatestReading(SensorBase):
    """
    Schema for reading a sensor with its latest reading data.
    Used by mobile app to display current AQI and readings in one request.
    """
    id: UUID
    latest_reading: Optional[dict] = Field(None, description="Latest reading data for this sensor")

    class Config:
        from_attributes = True

