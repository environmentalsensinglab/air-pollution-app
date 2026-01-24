import uuid
from datetime import datetime
from sqlalchemy import Column, Float, DateTime, ForeignKey, Index
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class Reading(Base):
    """
    Represents a single time-series reading from a sensor.
    
    INDEXING STRATEGY:
    - Primary queries: "Get readings for sensor X between time A and B"
    - Composite index on (sensor_id, timestamp) optimizes this pattern
    - Additional index on timestamp alone for time-based aggregations
    
    30-DAY RETENTION:
    - Auto-cleanup removes readings older than 30 days
    - Enables historical analysis (avg by time of day, trends, etc.)
    """
    __tablename__ = "readings"
    
    # Define composite indexes for common query patterns
    __table_args__ = (
        # Primary index: sensor + time range queries
        # "Get all readings for sensor X between date A and B"
        Index('ix_readings_sensor_timestamp', 'sensor_id', 'timestamp'),
        
        # Secondary index: time-based aggregations across all sensors
        # "Get average PM2.5 at 8am across all sensors"
        Index('ix_readings_timestamp_hour', 'timestamp'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    
    timestamp = Column(DateTime(timezone=True), nullable=False, index=True)

    # Foreign key to the sensor that produced this reading
    sensor_id = Column(UUID(as_uuid=True), ForeignKey("sensors.id"), nullable=False, index=True)
    
    # --- Air Quality Data ---
    # Particulate Matter (PM) readings in μg/m³
    pm1_0 = Column("pm1.0", Float, nullable=True)
    pm2_5 = Column("pm2.5", Float, nullable=True)
    pm10_0 = Column("pm10.0", Float, nullable=True)
    
    # --- Weather Data ---
    # Temperature stored in Celsius
    temperature_c = Column(Float, nullable=True)
    # Relative humidity in %
    humidity = Column(Float, nullable=True)
    # Atmospheric pressure in millibars
    pressure = Column(Float, nullable=True)

    # --- Particle Counts ---
    # Raw particle counts per deciliter
    pm0_3_um_count = Column("0.3_um_count", Float, nullable=True)
    pm0_5_um_count = Column("0.5_um_count", Float, nullable=True)
    pm1_0_um_count = Column("1.0_um_count", Float, nullable=True)
    pm2_5_um_count = Column("2.5_um_count", Float, nullable=True)
    pm5_0_um_count = Column("5.0_um_count", Float, nullable=True)
    pm10_0_um_count = Column("10.0_um_count", Float, nullable=True)

    # Establish a many-to-one relationship with the Sensor model.
    # The back_populates argument should match the relationship name in the Sensor model.
    sensor = relationship("Sensor", back_populates="readings")

