from uuid import UUID
from datetime import datetime
from typing import Sequence
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.reading import Reading
from app.schemas.reading import ReadingCreate


class ReadingRepository:
    """
    Repository for reading data access.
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
    ) -> Sequence[Reading]:
        """
        Get all readings for a specific sensor within a time range.
        """
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= start_time)
            .where(Reading.timestamp <= end_time)
            .order_by(Reading.timestamp.asc())
        )
        result = await self.session.execute(stmt)
        return result.scalars().all()

