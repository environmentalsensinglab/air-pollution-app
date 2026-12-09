from typing import Annotated, Set
from uuid import UUID
from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.repositories.sensor import SensorRepository
from app.repositories.reading import ReadingRepository


def get_sensor_repository(
    session: Annotated[AsyncSession, Depends(get_session)]
) -> SensorRepository:
    """
    Dependency that provides an instance of SensorRepository.
    """
    return SensorRepository(session)


def get_reading_repository(
    session: Annotated[AsyncSession, Depends(get_session)]
) -> ReadingRepository:
    """
    Dependency that provides an instance of ReadingRepository.
    """
    return ReadingRepository(session)


async def get_visible_sensor_ids(
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
) -> Set[UUID]:
    """
    Dependency: ids of the sensors the public may see (not hidden, inside an
    active polling box). Tests override it instead of needing a database.
    """
    return await repo.visible_ids()
