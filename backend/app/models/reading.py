import uuid
from datetime import datetime
from sqlalchemy import Column, Float, DateTime, ForeignKey, Index, String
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
    
    AQI VALUES:
    - aqi_value: Calculated AQI (0-500 scale) from PM2.5
    - aqi_category: Human-readable category (Good, Moderate, etc.)
    - Calculated at insert time using configured algorithm (US EPA or EU)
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
        
        # AQI-based queries: "Get all readings where AQI > 150"
        # Useful for filtering unhealthy readings on map
        Index('ix_readings_aqi_value', 'aqi_value'),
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

    # --- AQI (Air Quality Index) ---
    # Calculated from PM2.5 using configured algorithm (US EPA or EU)
    # Stored at insert time for fast map queries
    # WHY STORE: Avoid recalculating for every map render request
    # WHY NOT JUST CACHE: Historical AQI queries need DB-level filtering
    aqi_value = Column(Float, nullable=True, index=True)
    
    # Human-readable AQI category for display
    # Values: "Good", "Moderate", "Unhealthy for Sensitive Groups",
    #         "Unhealthy", "Very Unhealthy", "Hazardous", "Unknown"
    aqi_category = Column(String(50), nullable=True)
    
    # Hex color code for map display (e.g., "#00E400" for green/good)
    # Pre-calculated to avoid frontend computation
    aqi_color = Column(String(7), nullable=True)

    # Establish a many-to-one relationship with the Sensor model.
    # The back_populates argument should match the relationship name in the Sensor model.
    sensor = relationship("Sensor", back_populates="readings")

