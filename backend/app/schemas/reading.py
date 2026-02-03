from datetime import datetime
from uuid import UUID
from pydantic import BaseModel, Field
from typing import Optional


class ReadingBase(BaseModel):
    """
    Base schema for sensor reading data.
    
    Contains all fields that are shared between create and read operations.
    AQI fields are included in output but calculated automatically on insert.
    """
    timestamp: datetime = Field(..., example="2024-01-01T12:00:00Z")
    pm1_0: float | None = Field(None, alias="pm1.0", example=5.2)
    pm2_5: float | None = Field(None, alias="pm2.5", example=15.8)
    pm10_0: float | None = Field(None, alias="pm10.0", example=25.1)
    temperature_c: float | None = Field(None, example=22.5)
    humidity: float | None = Field(None, example=45.5)
    pressure: float | None = Field(None, example=1012.5)
    pm0_3_um_count: float | None = Field(None, alias="0.3_um_count", example=1000)
    pm0_5_um_count: float | None = Field(None, alias="0.5_um_count", example=500)
    pm1_0_um_count: float | None = Field(None, alias="1.0_um_count", example=100)
    pm2_5_um_count: float | None = Field(None, alias="2.5_um_count", example=10)
    pm5_0_um_count: float | None = Field(None, alias="5.0_um_count", example=2)
    pm10_0_um_count: float | None = Field(None, alias="10.0_um_count", example=1)
    
    # --- AQI Fields ---
    # Calculated automatically from PM2.5 when reading is created
    # Included in responses for map display
    aqi_value: float | None = Field(
        None,
        description="Air Quality Index (0-500 scale)",
        example=52
    )
    aqi_category: str | None = Field(
        None,
        description="Human-readable AQI category",
        example="Moderate"
    )
    aqi_color: str | None = Field(
        None,
        description="Hex color code for map display",
        example="#FFFF00"
    )

    class Config:
        from_attributes = True
        populate_by_name = True


class ReadingCreate(ReadingBase):
    """
    Schema used for creating a new reading in the database.
    Requires the sensor_id to link it to a sensor.
    """
    sensor_id: UUID


class ReadingRead(ReadingBase):
    """
    Schema for returning a reading from the API.
    Includes the reading's own ID.
    """
    id: UUID
