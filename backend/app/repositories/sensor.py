from datetime import datetime, timezone
from uuid import UUID
from typing import Optional, List, Sequence
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.models.polling import PollingBox
from app.models.sensor import Sensor
from app.repositories.reading import HIDE_AFTER, ReadingRepository, serialize_reading

def box_ids_containing(lat: float, lon: float, boxes) -> List[str]:
    """Ids of the boxes whose rectangle contains the point (edges included)."""
    return [
        str(b.id) for b in boxes
        if b.south <= lat <= b.north and b.west <= lon <= b.east
    ]


class SensorRepository:
    """
    Repository for sensor data access.
    """

    def __init__(self, session: AsyncSession):
        self.session = session

    async def create(self, data: dict) -> Sensor:
        """
        Create a new sensor.
        """
        sensor = Sensor(**data)
        self.session.add(sensor)
        await self.session.commit()
        await self.session.refresh(sensor)
        return sensor

    async def get_by_id(self, sensor_id: UUID) -> Optional[Sensor]:
        """
        Get a sensor by its ID.
        """
        result = await self.session.execute(select(Sensor).filter_by(id=sensor_id))
        return result.scalars().first()

    async def get_by_provider_sensor_id(self, provider_sensor_id: str) -> Optional[Sensor]:
        """
        Get a sensor by its provider_sensor_id (PurpleAir sensor_index).
        
        USED BY: purpleair_poller.py to look up sensor_id (UUID) from sensor_index (int)
        
        WHY: PurpleAir API returns sensor_index (e.g., 12345)
             Our Sensor model stores it as provider_sensor_id (e.g., "12345")
             We need to convert it to sensor_id (UUID) for Reading insert
        
        ARGS:
        - provider_sensor_id: String version of PurpleAir sensor_index
        
        RETURNS:
        - Sensor object if found, None if not found
        """
        result = await self.session.execute(
            select(Sensor).where(Sensor.provider_sensor_id == provider_sensor_id)
        )
        return result.scalars().first()

    async def get_all(self) -> Sequence[Sensor]:
        """
        Get all sensors.
        """
        result = await self.session.execute(select(Sensor))
        return result.scalars().all()

    async def get_all_with_latest_readings(self) -> List[dict]:
        """
        Get all sensors with their latest reading data embedded.

        USED BY: Mobile app to display sensors with current AQI in one request.

        PERFORMANCE: Two queries total regardless of sensor count (previously
        N+1: one query for sensors, then one per-sensor query for its latest
        reading). Reuses ReadingRepository.get_latest_for_all_sensors(), which
        already does this correctly via a single window-function JOIN.

        RETURNS:
        - List of dicts with sensor data + latest_reading embedded
        """
        sensors_result = await self.session.execute(
            select(Sensor).where(Sensor.is_hidden.is_(False))
        )
        sensors = sensors_result.scalars().all()

        boxes = (await self.session.execute(
            select(PollingBox).where(PollingBox.is_active.is_(True))
        )).scalars().all()

        reading_repo = ReadingRepository(self.session)
        latest_readings = await reading_repo.get_latest_for_all_sensors()
        readings_by_sensor = {r.sensor_id: r for r in latest_readings}

        cutoff = datetime.now(timezone.utc) - HIDE_AFTER
        response = []
        for sensor in sensors:
            reading = readings_by_sensor.get(sensor.id)
            # Skip sensors with no recent data at all: offline for a day.
            if reading is None or reading.timestamp < cutoff:
                continue
            # A sensor belongs to every active box whose rectangle contains it;
            # sensors outside all active boxes (old data from a removed or
            # disabled box) are not shown.
            box_ids = box_ids_containing(sensor.lat, sensor.lon, boxes)
            if not box_ids:
                continue
            response.append({
                "id": str(sensor.id),
                "provider": sensor.provider,
                "provider_sensor_id": sensor.provider_sensor_id,
                "name": sensor.display_name or sensor.name,
                "lat": sensor.lat,
                "lon": sensor.lon,
                "is_active": sensor.is_active,
                "box_ids": box_ids,
                "latest_reading": serialize_reading(reading),
            })

        return response

    async def get_all_in_bounds(
        self,
        north: float,
        south: float,
        east: float,
        west: float
    ) -> Sequence[Sensor]:
        """
        Get all sensors within a geographic bounding box.

        USED BY: map.py endpoint for geographic queries

        ARGS:
        - north: Northern latitude boundary
        - south: Southern latitude boundary
        - east: Eastern longitude boundary
        - west: Western longitude boundary

        RETURNS:
        - List of sensors with latitude/longitude within bounds
        """
        result = await self.session.execute(
            select(Sensor).where(
                (Sensor.lat >= south) &
                (Sensor.lat <= north) &
                (Sensor.lon >= west) &
                (Sensor.lon <= east)
            )
        )
        return result.scalars().all()

    async def update(self, sensor_id: UUID, data: dict) -> Optional[Sensor]:
        """
        Update a sensor.
        """
        sensor = await self.get_by_id(sensor_id)
        if sensor:
            for key, value in data.items():
                setattr(sensor, key, value)
            await self.session.commit()
            await self.session.refresh(sensor)
        return sensor

    async def delete(self, sensor_id: UUID) -> bool:
        """
        Delete a sensor.
        """
        sensor = await self.get_by_id(sensor_id)
        if sensor:
            await self.session.delete(sensor)
            await self.session.commit()
            return True
        return False
