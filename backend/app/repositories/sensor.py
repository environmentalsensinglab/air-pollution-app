from uuid import UUID
from typing import Optional, List, Sequence
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.models.sensor import Sensor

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

    async def get_all(self) -> Sequence[Sensor]:
        """
        Get all sensors.
        """
        result = await self.session.execute(select(Sensor))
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
