from datetime import datetime
from uuid import UUID
from pydantic import BaseModel, Field
from typing import Optional


class ReadingBase(BaseModel):
    """
    Base schema for sensor reading data with dual-channel A/B support.

    Contains all fields that are shared between create and read operations.
    Includes individual channel data, computed averages, and health monitoring.
    AQI fields are calculated automatically from averaged PM2.5 values.
    """
    timestamp: datetime = Field(..., example="2024-01-01T12:00:00Z")

    # === CHANNEL A DATA (Raw values from Channel A) ===
    pm1_0_atm_a: float | None = Field(None, alias="pm1.0_atm_a", example=5.1)
    pm2_5_atm_a: float | None = Field(None, alias="pm2.5_atm_a", example=15.6)
    pm10_0_atm_a: float | None = Field(None, alias="pm10.0_atm_a", example=24.8)
    pm1_0_cf_1_a: float | None = Field(None, alias="pm1.0_cf_1_a")
    pm2_5_cf_1_a: float | None = Field(None, alias="pm2.5_cf_1_a")
    pm10_0_cf_1_a: float | None = Field(None, alias="pm10.0_cf_1_a")
    temperature_a: float | None = Field(None, example=22.3)
    humidity_a: float | None = Field(None, example=44.8)
    pressure_a: float | None = Field(None, example=1012.1)
    pm0_3_um_count_a: float | None = Field(None, alias="0.3_um_count_a", example=1020)
    pm0_5_um_count_a: float | None = Field(None, alias="0.5_um_count_a", example=510)
    pm1_0_um_count_a: float | None = Field(None, alias="1.0_um_count_a", example=102)
    pm2_5_um_count_a: float | None = Field(None, alias="2.5_um_count_a", example=11)
    pm5_0_um_count_a: float | None = Field(None, alias="5.0_um_count_a", example=2)
    pm10_0_um_count_a: float | None = Field(None, alias="10.0_um_count_a", example=1)

    # === CHANNEL B DATA (Raw values from Channel B) ===
    pm1_0_atm_b: float | None = Field(None, alias="pm1.0_atm_b", example=5.3)
    pm2_5_atm_b: float | None = Field(None, alias="pm2.5_atm_b", example=16.0)
    pm10_0_atm_b: float | None = Field(None, alias="pm10.0_atm_b", example=25.4)
    pm1_0_cf_1_b: float | None = Field(None, alias="pm1.0_cf_1_b")
    pm2_5_cf_1_b: float | None = Field(None, alias="pm2.5_cf_1_b")
    pm10_0_cf_1_b: float | None = Field(None, alias="pm10.0_cf_1_b")
    temperature_b: float | None = Field(None, example=22.7)
    humidity_b: float | None = Field(None, example=46.2)
    pressure_b: float | None = Field(None, example=1012.9)
    pm0_3_um_count_b: float | None = Field(None, alias="0.3_um_count_b", example=980)
    pm0_5_um_count_b: float | None = Field(None, alias="0.5_um_count_b", example=490)
    pm1_0_um_count_b: float | None = Field(None, alias="1.0_um_count_b", example=98)
    pm2_5_um_count_b: float | None = Field(None, alias="2.5_um_count_b", example=9)
    pm5_0_um_count_b: float | None = Field(None, alias="5.0_um_count_b", example=2)
    pm10_0_um_count_b: float | None = Field(None, alias="10.0_um_count_b", example=1)

    # === COMPUTED AVERAGES (For display and AQI calculation) ===
    pm1_0: float | None = Field(None, alias="pm1.0", example=5.2, description="Average PM1.0 from channels A&B")
    pm2_5: float | None = Field(None, alias="pm2.5", example=15.8, description="Average PM2.5 from channels A&B")
    pm10_0: float | None = Field(None, alias="pm10.0", example=25.1, description="Average PM10.0 from channels A&B")
    pm1_0_cf_1: float | None = Field(None, alias="pm1.0_cf_1", description="Average CF=1 PM1.0 from channels A&B")
    pm2_5_cf_1: float | None = Field(None, alias="pm2.5_cf_1", description="Average CF=1 PM2.5 from channels A&B")
    pm10_0_cf_1: float | None = Field(None, alias="pm10.0_cf_1", description="Average CF=1 PM10.0 from channels A&B")
    pm2_5_corrected: float | None = Field(None, description="EPA (Barkjohn) humidity-corrected PM2.5 — diagnostic only, not used for AQI")
    pm2_5_10min: float | None = Field(None, alias="pm2.5_10minute", description="10-minute window average of atm PM2.5 (matches PurpleAir map)")
    temperature_c: float | None = Field(None, example=22.5, description="Raw temperature inside the sensor housing (C)")
    humidity: float | None = Field(None, example=45.5, description="Raw relative humidity inside the sensor housing (%)")
    pressure: float | None = Field(None, example=1012.5, description="Average pressure from channels A&B")
    pm0_3_um_count: float | None = Field(None, alias="0.3_um_count", example=1000, description="Average particle count from channels A&B")
    pm0_5_um_count: float | None = Field(None, alias="0.5_um_count", example=500)
    pm1_0_um_count: float | None = Field(None, alias="1.0_um_count", example=100)
    pm2_5_um_count: float | None = Field(None, alias="2.5_um_count", example=10)
    pm5_0_um_count: float | None = Field(None, alias="5.0_um_count", example=2)
    pm10_0_um_count: float | None = Field(None, alias="10.0_um_count", example=1)

    # === CHANNEL HEALTH MONITORING ===
    channel_a_status: str | None = Field(
        None,
        example="healthy",
        description="Health status of Channel A: healthy, error, missing, offline"
    )
    channel_b_status: str | None = Field(
        None,
        example="healthy",
        description="Health status of Channel B: healthy, error, missing, offline"
    )
    channel_disagreement: bool = Field(
        False,
        description="True if channels A and B disagree by >30% threshold"
    )
    channel_disagreement_percent: float | None = Field(
        None,
        example=2.5,
        description="Actual percentage difference between channels A and B"
    )
    confidence: float | None = Field(
        None,
        example=98,
        description="PurpleAir data-quality confidence (0-100)"
    )

    channel_flags: int | None = Field(None, description="PurpleAir bitmask: 0 ok, 1 A downgraded, 2 B downgraded, 3 both")
    rssi: float | None = Field(None, description="WiFi signal strength (dBm)")
    uptime: int | None = Field(None, description="Minutes since the sensor rebooted")
    ingest_version: int | None = Field(None, description="NULL: legacy row, 2: PurpleAir last_seen + pm2.5_10minute")

    # === SENSOR ANOMALY / HEALTH FLAG ===
    health_status: str | None = Field(
        None,
        example="ok",
        description="Overall sensor health: ok, degraded, unreliable, stale, offline"
    )
    health_reason: str | None = Field(
        None,
        example="Channels A/B disagree",
        description="Short explanation when health_status is not ok"
    )

    # === AQI FIELDS ===
    # Calculated automatically from averaged PM2.5 when reading is created
    # Included in responses for map display
    aqi_value: float | None = Field(
        None,
        description="Air Quality Index (0-500 scale) calculated from PM2.5 average",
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
    Includes the reading's own ID and all dual-channel data.
    """
    id: UUID
    temperature_est_c: float | None = Field(None, description="Estimated ambient temperature (C), generated by the database")
    humidity_est: float | None = Field(None, description="Estimated ambient relative humidity (%), generated by the database")


class ReadingPublic(BaseModel):
    """
    Simplified schema for public API responses (non-researcher users).
    Only includes averaged data, not individual channel details.
    """
    id: UUID
    timestamp: datetime

    # Only averages for public users
    pm1_0: float | None = Field(None, alias="pm1.0")
    pm2_5: float | None = Field(None, alias="pm2.5")
    pm10_0: float | None = Field(None, alias="pm10.0")
    temperature_c: float | None = None
    humidity: float | None = None
    pressure: float | None = None

    # AQI data (public)
    aqi_value: float | None = None
    aqi_category: str | None = None
    aqi_color: str | None = None

    # Basic health status (no detailed channel info)
    sensor_status: str | None = Field(
        None,
        example="healthy",
        description="Overall sensor status: healthy, warning, error"
    )

    class Config:
        from_attributes = True
        populate_by_name = True


class ReadingChannelComparison(BaseModel):
    """
    Schema for researcher-only endpoint showing detailed channel comparison.
    Used for diagnostics and channel health analysis.
    """
    id: UUID
    timestamp: datetime
    sensor_id: UUID

    # Channel comparison data
    channel_a: dict = Field(..., description="All Channel A measurements")
    channel_b: dict = Field(..., description="All Channel B measurements")
    averages: dict = Field(..., description="Calculated averages")

    # Health analysis
    channel_a_status: str
    channel_b_status: str
    channel_disagreement: bool
    channel_disagreement_percent: float | None

    # Recommendations
    recommended_action: str | None = Field(
        None,
        example="Monitor - channels showing minor disagreement",
        description="Suggested action based on channel health"
    )

    class Config:
        from_attributes = True
