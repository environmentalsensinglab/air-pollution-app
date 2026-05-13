from uuid import UUID
from typing import Optional, List, Sequence
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.models.sensor import Sensor
from app.models.reading import Reading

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

        RETURNS:
        - List of dicts with sensor data + latest_reading embedded
        """
        # Get ALL sensors
        sensors_result = await self.session.execute(select(Sensor))
        sensors = sensors_result.scalars().all()

        response = []
        for sensor in sensors:
            sensor_dict = {
                "id": str(sensor.id),
                "provider": sensor.provider,
                "provider_sensor_id": sensor.provider_sensor_id,
                "name": sensor.name,
                "lat": sensor.lat,
                "lon": sensor.lon,
                "is_active": sensor.is_active,
                "latest_reading": None
            }

            # Fetch latest reading for this sensor
            latest_reading_result = await self.session.execute(
                select(Reading)
                .where(Reading.sensor_id == sensor.id)
                .order_by(Reading.timestamp.desc())
                .limit(1)
            )
            reading = latest_reading_result.scalars().first()
            if reading:
                sensor_dict["latest_reading"] = {
                    "id": str(reading.id),
                    "timestamp": reading.timestamp.isoformat(),
                    "pm2_5": reading.pm2_5,
                    "aqi_value": reading.aqi_value,
                    "aqi_category": reading.aqi_category,
                    "aqi_color": reading.aqi_color,
                }

            response.append(sensor_dict)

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
                (Sensor.latitude >= south) &
                (Sensor.latitude <= north) &
                (Sensor.longitude >= west) &
                (Sensor.longitude <= east)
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
