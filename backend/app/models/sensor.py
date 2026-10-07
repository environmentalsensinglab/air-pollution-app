import uuid
from sqlalchemy import Column, DateTime, String, Float, Boolean, Integer
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class Sensor(Base):
    __tablename__ = "sensors"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    provider = Column(String, nullable=False, default="PurpleAir")
    
    # The 'sensor_index' from the PurpleAir API
    provider_sensor_id = Column(Integer, nullable=False, unique=True, index=True)

    name = Column(String, nullable=True)
    # Set by an admin; shown instead of the PurpleAir name when present.
    display_name = Column(String, nullable=True)
    # Hidden sensors are polled and stored but not shown publicly.
    is_hidden = Column(Boolean, nullable=False, default=False)
    # Newest PurpleAir report we have seen from this sensor.
    last_seen_at = Column(DateTime(timezone=True), nullable=True)

    lat = Column(Float, nullable=False)
    lon = Column(Float, nullable=False)

    is_active = Column(Boolean, default=True, nullable=False)

    # Establish a one-to-many relationship with the Reading model
    readings = relationship("Reading", back_populates="sensor", cascade="all, delete-orphan")
