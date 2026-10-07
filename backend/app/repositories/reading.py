from uuid import UUID
from datetime import datetime, timedelta, timezone
from typing import Sequence, Optional
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.purpleair_config import POLLING_INTERVAL_SECONDS
from app.models.reading import Reading
from app.schemas.reading import ReadingCreate


# Pagination constants
DEFAULT_LIMIT = 100
MAX_LIMIT = 1000

# A "latest" reading older than this is shown as stale (missed ~3 polls).
STALE_AFTER = timedelta(seconds=3 * POLLING_INTERVAL_SECONDS)
# A sensor whose newest reading is older than this is treated as gone (offline
# for a day, or no longer inside the monitored area) and hidden from the list.
HIDE_AFTER = timedelta(hours=24)


def serialize_reading(reading: Reading) -> dict:
    """
    Serialize a Reading ORM row into the JSON shape the Flutter app consumes.

    Single source of truth so every endpoint that embeds a "latest_reading"
    (sensors/with-readings, map/sensors-in-bounds) returns the same fields:
    averages + per-channel A/B values, the cf_1/EPA-corrected PM2.5, and the
    derived sensor health flag.

    health_status is re-evaluated against the reading's age: health is
    computed at insert time, so a sensor that stopped reporting would
    otherwise keep showing its last value as if it were current.
    """
    if reading is None:
        return None
    health_status, health_reason = reading.health_status, reading.health_reason
    age = datetime.now(timezone.utc) - reading.timestamp
    if age > STALE_AFTER:
        health_status = "stale"
        health_reason = f"No update for {int(age.total_seconds() // 60)} min"
    return {
        "id": str(reading.id),
        "sensor_id": str(reading.sensor_id),
        "timestamp": reading.timestamp.isoformat(),
        # PM2.5: display the 10-minute window average of RAW atm PM2.5 — this
        # is what map.purpleair.com's "US EPA PM2.5 (AQI) 10-minute" layer
        # actually shows (verified live, see purpleair_poller._compute_aqi's
        # docstring), falling back to the real-time atm average. The
        # Barkjohn-corrected value is exposed separately (pm2_5_corrected) as
        # diagnostic data — it is NOT what drives AQI or this headline value.
        "pm2_5": reading.pm2_5_10min if reading.pm2_5_10min is not None else reading.pm2_5,
        "pm2_5_a": reading.pm2_5_atm_a,
        "pm2_5_b": reading.pm2_5_atm_b,
        "pm2_5_atm": reading.pm2_5,
        "pm2_5_10min": reading.pm2_5_10min,
        "pm2_5_cf_1": reading.pm2_5_cf_1,
        "pm2_5_corrected": reading.pm2_5_corrected,
        # PM10 / PM1
        "pm10_0": reading.pm10_0,
        "pm10_0_a": reading.pm10_0_atm_a,
        "pm10_0_b": reading.pm10_0_atm_b,
        "pm1_0": reading.pm1_0,
        # Weather (average + per channel)
        "temperature_c": reading.temperature_c,
        "temperature_a": reading.temperature_a,
        "temperature_b": reading.temperature_b,
        "humidity": reading.humidity,
        "humidity_a": reading.humidity_a,
        "humidity_b": reading.humidity_b,
        "pressure": reading.pressure,
        # AQI
        "aqi_value": reading.aqi_value,
        "aqi_category": reading.aqi_category,
        "aqi_color": reading.aqi_color,
        # Health / channel diagnostics
        "channel_disagreement": reading.channel_disagreement,
        "channel_a_status": reading.channel_a_status,
        "channel_b_status": reading.channel_b_status,
        "confidence": reading.confidence,
        "health_status": health_status,
        "health_reason": health_reason,
    }


class ReadingRepository:
    """
    Repository for reading data access.
    
    PAGINATION:
    All list methods support pagination with limit/offset.
    - Default limit: 100 (reasonable for mobile)
    - Max limit: 1000 (prevents memory exhaustion)
    - Offset: 0-based
    """
    def __init__(self, session: AsyncSession):
        self.session = session

    async def create(self, data: ReadingCreate) -> Reading:
        """
        Create a new reading record.
        """
        reading = Reading(**data.model_dump())
        self.session.add(reading)
        await self.session.commit()
        await self.session.refresh(reading)
        return reading
        
    async def create_bulk(self, readings_data: list[ReadingCreate]) -> Sequence[Reading]:
        """
        Bulk create new reading records.
        This is much more efficient for inserting many readings at once.
        """
        readings = [Reading(**data.model_dump()) for data in readings_data]
        self.session.add_all(readings)
        await self.session.commit()
        # Note: Bulk operations with 'returning' are backend-specific. 
        # A simple commit is more portable. The objects in the 'readings' list 
        # will have their server-set defaults (like 'id') populated after the commit,
        # but you might need to expire/refresh them if you need to access them immediately.
        # For ingestion, often we just need to know the insert succeeded.
        return readings

    async def get_for_sensor(
        self,
        sensor_id: UUID,
        start_time: datetime,
        end_time: datetime,
        limit: int = DEFAULT_LIMIT,
        offset: int = 0,
    ) -> Sequence[Reading]:
        """
        Get readings for a specific sensor within a time range.
        
        PAGINATION:
        - limit: Max number of results (default 100, max 1000)
        - offset: Number of results to skip (for paging)
        
        ORDERING: By timestamp ascending (oldest first)
        
        PERFORMANCE: Uses composite index (sensor_id, timestamp)
        """
        # Enforce max limit to prevent memory exhaustion
        if limit > MAX_LIMIT:
            limit = MAX_LIMIT
        if limit < 1:
            limit = DEFAULT_LIMIT
        if offset < 0:
            offset = 0
            
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= start_time)
            .where(Reading.timestamp <= end_time)
            .order_by(Reading.timestamp.asc())
            .limit(limit)
            .offset(offset)
        )
        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def count_for_sensor(
        self,
        sensor_id: UUID,
        start_time: datetime,
        end_time: datetime,
    ) -> int:
        """
        Count readings for a sensor within a time range.
        
        Useful for pagination: tells frontend total number of pages.
        """
        stmt = (
            select(func.count(Reading.id))
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= start_time)
            .where(Reading.timestamp <= end_time)
        )
        result = await self.session.execute(stmt)
        return result.scalar_one()

    async def get_recent_pm25_window_samples(self, sensor_id: UUID, since: datetime):
        """
        Return recent (pm2_5, pm2_5_cf_1, humidity) rows for a sensor since a
        cutoff time — used to compute the 10-minute window averages that feed
        the Barkjohn EPA correction (cf_1 + humidity) and the raw atm fallback.
        """
        stmt = (
            select(Reading.pm2_5, Reading.pm2_5_cf_1, Reading.humidity)
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= since)
            .order_by(Reading.timestamp.desc())
        )
        result = await self.session.execute(stmt)
        return result.all()

    async def get_latest_for_sensor(self, sensor_id: UUID) -> Optional[Reading]:
        """
        Get the most recent reading for a sensor.
        
        Useful for map display: show current AQI for each sensor.
        """
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .order_by(Reading.timestamp.desc())
            .limit(1)
        )
        result = await self.session.execute(stmt)
        return result.scalar_one_or_none()

    async def get_latest_for_all_sensors(self) -> Sequence[Reading]:
        """
        Get the most recent reading for ALL sensors.
        
        Optimized for map display: one query gets all latest readings.
        Uses window function for efficiency.
        
        NOTE: This is a complex query. If performance becomes an issue,
        consider caching the result in Redis.
        """
        # Subquery to get max timestamp per sensor
        subquery = (
            select(
                Reading.sensor_id,
                func.max(Reading.timestamp).label("max_timestamp")
            )
            .group_by(Reading.sensor_id)
            .subquery()
        )
        
        # Join to get full reading rows
        stmt = (
            select(Reading)
            .join(
                subquery,
                (Reading.sensor_id == subquery.c.sensor_id) &
                (Reading.timestamp == subquery.c.max_timestamp)
            )
        )

        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def get_latest_for_sensors(self, sensor_ids: list[UUID]) -> Sequence[Reading]:
        """
        Get the most recent reading for a specific list of sensors.

        USED BY: map.py endpoint to get latest readings for sensors in a geographic area

        ARGS:
        - sensor_ids: List of sensor UUIDs

        RETURNS:
        - Most recent reading for each sensor in the list
        """
        if not sensor_ids:
            return []

        # Subquery to get max timestamp per sensor
        subquery = (
            select(
                Reading.sensor_id,
                func.max(Reading.timestamp).label("max_timestamp")
            )
            .where(Reading.sensor_id.in_(sensor_ids))
            .group_by(Reading.sensor_id)
            .subquery()
        )

        # Join to get full reading rows
        stmt = (
            select(Reading)
            .join(
                subquery,
                (Reading.sensor_id == subquery.c.sensor_id) &
                (Reading.timestamp == subquery.c.max_timestamp)
            )
        )

        result = await self.session.execute(stmt)
        return result.scalars().all()
