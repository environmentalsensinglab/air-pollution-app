from typing import Annotated
from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.repositories.sensor import SensorRepository


def get_sensor_repository(
    session: Annotated[AsyncSession, Depends(get_session)]
) -> SensorRepository:
    """
    Dependency that provides an instance of SensorRepository.
    """
    return SensorRepository(session)
