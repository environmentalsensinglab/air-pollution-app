import uuid
from sqlalchemy import Column, String, Float, Boolean
from sqlalchemy.dialects.postgresql import UUID

from app.core.database import Base


class Sensor(Base):
    __tablename__ = "sensors"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    provider = Column(String, nullable=False)
    provider_sensor_id = Column(String, nullable=False, unique=True)

    name = Column(String, nullable=True)

    lat = Column(Float, nullable=False)
    lon = Column(Float, nullable=False)

    is_active = Column(Boolean, default=True)
