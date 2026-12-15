import uuid
from datetime import datetime
from sqlalchemy import Column, Computed, Float, DateTime, ForeignKey, Index, Integer, String, Boolean, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class Reading(Base):
    """
    Represents a single time-series reading from a sensor with dual-channel A/B data support.

    DUAL-CHANNEL DATA:
    - PurpleAir sensors have two independent channels (A and B)
    - Each channel has its own PM sensors, temp/humidity/pressure sensors
    - *_a fields: Channel A raw values
    - *_b fields: Channel B raw values
    - *_avg fields: Computed averages for display (when both channels are healthy)

    CHANNEL HEALTH MONITORING:
    - channel_a_status: "healthy", "error", "missing", "offline"
    - channel_b_status: Same status options as channel A
    - channel_disagreement: True if A and B values differ by >30% threshold

    INDEXING STRATEGY:
    - Primary queries: "Get readings for sensor X between time A and B"
    - Composite index on (sensor_id, timestamp) optimizes this pattern
    - Additional index on timestamp alone for time-based aggregations
    - Channel health indexes for error detection queries

    RETENTION:
    - A daily job removes readings older than DATA_RETENTION_DAYS (default 365)
    - Enables historical analysis (avg by time of day, trends, etc.)

    AQI VALUES:
    - aqi_value: Calculated AQI (0-500 scale) from PM2.5 average
    - aqi_category: Human-readable category (Good, Moderate, etc.)
    - Calculated at insert time using configured algorithm (US EPA or EU)
    """
    __tablename__ = "readings"

    # One row per (sensor, PurpleAir last_seen). The unique index also serves
    # the main query "readings for sensor X between time A and B".
    __table_args__ = (
        # Also carries the averaged columns, so graphs read the index alone
        # (migration b8c9d0e1f2a3).
        Index('uq_readings_sensor_timestamp', 'sensor_id', 'timestamp', unique=True,
              postgresql_include=['pm2.5', 'pm10.0', 'pm1.0', 'temperature_est_c',
                                  'humidity_est', 'pressure', 'health_status']),
        # Time-range scans across all sensors (aggregates, exports, retention).
        Index('ix_readings_timestamp', 'timestamp'),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # PurpleAir's last_seen for this report (v2 rows); poll time for older rows.
    timestamp = Column(DateTime(timezone=True), nullable=False)

    # Foreign key to the sensor that produced this reading
    sensor_id = Column(UUID(as_uuid=True), ForeignKey("sensors.id"), nullable=False)

    # === CHANNEL A DATA (Raw values from Channel A) ===
    # Particulate Matter (PM) readings in μg/m³
    pm1_0_atm_a = Column("pm1.0_atm_a", Float, nullable=True)
    pm2_5_atm_a = Column("pm2.5_atm_a", Float, nullable=True)
    pm10_0_atm_a = Column("pm10.0_atm_a", Float, nullable=True)

    # CF=1 PM (μg/m³) from Channel A - input to the US EPA AQI correction
    pm1_0_cf_1_a = Column("pm1.0_cf_1_a", Float, nullable=True)
    pm2_5_cf_1_a = Column("pm2.5_cf_1_a", Float, nullable=True)
    pm10_0_cf_1_a = Column("pm10.0_cf_1_a", Float, nullable=True)

    # Weather data from Channel A
    # Temperature stored in Celsius (converted from Fahrenheit)
    temperature_a = Column(Float, nullable=True)
    # Relative humidity in %
    humidity_a = Column(Float, nullable=True)
    # Atmospheric pressure in millibars
    pressure_a = Column(Float, nullable=True)

    # Particle counts from Channel A (per deciliter)
    pm0_3_um_count_a = Column("0.3_um_count_a", Float, nullable=True)
    pm0_5_um_count_a = Column("0.5_um_count_a", Float, nullable=True)
    pm1_0_um_count_a = Column("1.0_um_count_a", Float, nullable=True)
    pm2_5_um_count_a = Column("2.5_um_count_a", Float, nullable=True)
    pm5_0_um_count_a = Column("5.0_um_count_a", Float, nullable=True)
    pm10_0_um_count_a = Column("10.0_um_count_a", Float, nullable=True)

    # === CHANNEL B DATA (Raw values from Channel B) ===
    # Particulate Matter (PM) readings in μg/m³
    pm1_0_atm_b = Column("pm1.0_atm_b", Float, nullable=True)
    pm2_5_atm_b = Column("pm2.5_atm_b", Float, nullable=True)
    pm10_0_atm_b = Column("pm10.0_atm_b", Float, nullable=True)

    # CF=1 PM (μg/m³) from Channel B - input to the US EPA AQI correction
    pm1_0_cf_1_b = Column("pm1.0_cf_1_b", Float, nullable=True)
    pm2_5_cf_1_b = Column("pm2.5_cf_1_b", Float, nullable=True)
    pm10_0_cf_1_b = Column("pm10.0_cf_1_b", Float, nullable=True)

    # Weather data from Channel B
    # Temperature stored in Celsius (converted from Fahrenheit)
    temperature_b = Column(Float, nullable=True)
    # Relative humidity in %
    humidity_b = Column(Float, nullable=True)
    # Atmospheric pressure in millibars
    pressure_b = Column(Float, nullable=True)

    # Particle counts from Channel B (per deciliter)
    pm0_3_um_count_b = Column("0.3_um_count_b", Float, nullable=True)
    pm0_5_um_count_b = Column("0.5_um_count_b", Float, nullable=True)
    pm1_0_um_count_b = Column("1.0_um_count_b", Float, nullable=True)
    pm2_5_um_count_b = Column("2.5_um_count_b", Float, nullable=True)
    pm5_0_um_count_b = Column("5.0_um_count_b", Float, nullable=True)
    pm10_0_um_count_b = Column("10.0_um_count_b", Float, nullable=True)

    # === COMPUTED AVERAGES (For display and AQI calculation) ===
    # Simple averages when both channels are healthy: (A + B) / 2
    # Uses single channel value when other is missing/error
    pm1_0 = Column("pm1.0", Float, nullable=True)  # Average PM1.0
    pm2_5 = Column("pm2.5", Float, nullable=True)  # Average PM2.5 (raw atm avg)
    pm10_0 = Column("pm10.0", Float, nullable=True)  # Average PM10.0

    # Average CF=1 PM2.5 (A+B) and the Barkjohn EPA-corrected PM2.5.
    # DIAGNOSTIC ONLY: AQI is computed from raw atm PM2.5 (pm2_5_10min), which
    # is what map.purpleair.com's "US EPA PM2.5 (AQI)" layer shows — verified
    # live. See purpleair_poller._compute_aqi.
    pm1_0_cf_1 = Column("pm1.0_cf_1", Float, nullable=True)
    pm2_5_cf_1 = Column("pm2.5_cf_1", Float, nullable=True)
    pm10_0_cf_1 = Column("pm10.0_cf_1", Float, nullable=True)
    pm2_5_corrected = Column(Float, nullable=True)

    # PurpleAir's own 10-minute running average of atm PM2.5 ("pm2.5_10minute").
    # It is BOTH the AQI input and the value we display, so the app matches
    # map.purpleair.com. Rows before ingest_version 2 hold our own 2-3 snapshot
    # average instead.
    pm2_5_10min = Column("pm2.5_10minute", Float, nullable=True)

    # Weather averages
    temperature_c = Column(Float, nullable=True)
    humidity = Column(Float, nullable=True)
    pressure = Column(Float, nullable=True)

    # Ambient estimates (stored generated columns, see migration readings_v2).
    # The raw values above are measured INSIDE the sensor housing; these apply
    # the Lance Wallace corrections PurpleAir's map uses for "Estimated"
    # temperature (T_F = 1.0227 * raw_F - 9.3755, i.e. in Celsius
    # 1.0227 * raw_C - 4.80506) and relative humidity (1.4498 * raw + 7.022).
    temperature_est_c = Column(Float, Computed("1.0227 * temperature_c - 4.80506", persisted=True))
    humidity_est = Column(
        Float,
        Computed("LEAST(100.0, GREATEST(0.0, 1.4498 * humidity + 7.022))", persisted=True),
    )

    # Particle count averages
    pm0_3_um_count = Column("0.3_um_count", Float, nullable=True)
    pm0_5_um_count = Column("0.5_um_count", Float, nullable=True)
    pm1_0_um_count = Column("1.0_um_count", Float, nullable=True)
    pm2_5_um_count = Column("2.5_um_count", Float, nullable=True)
    pm5_0_um_count = Column("5.0_um_count", Float, nullable=True)
    pm10_0_um_count = Column("10.0_um_count", Float, nullable=True)

    # === CHANNEL HEALTH STATUS ===
    # Possible values: "healthy", "error", "missing", "offline"
    channel_a_status = Column(String(20), nullable=True, default="healthy")
    channel_b_status = Column(String(20), nullable=True, default="healthy")

    # Channel disagreement flag (True if A/B differ by >30%)
    channel_disagreement = Column(Boolean, nullable=False, default=False)

    # Additional health metrics
    channel_disagreement_percent = Column(Float, nullable=True)  # Actual percentage difference

    # PurpleAir data-quality confidence (0-100) for this reading
    confidence = Column(Float, nullable=True)

    # PurpleAir channel_flags bitmask: 0 ok, 1 A downgraded, 2 B downgraded, 3 both
    channel_flags = Column(Integer, nullable=True)
    # Device diagnostics: WiFi signal (dBm) and minutes since reboot
    rssi = Column(Float, nullable=True)
    uptime = Column(Integer, nullable=True)
    # NULL = rows from before 2026-10 (poll-time stamps, own 10-min average);
    # 2 = PurpleAir last_seen stamps and pm2.5_10minute.
    ingest_version = Column(Integer, nullable=True)

    # === SENSOR ANOMALY / HEALTH FLAG ===
    # Derived overall status for the frontend: "ok" | "degraded" | "unreliable" | "stale" | "offline"
    # (see app/services/sensor_health.py). health_reason holds a short explanation.
    health_status = Column(String(20), nullable=True, default="ok")
    health_reason = Column(String(200), nullable=True)

    # === AQI (Air Quality Index) ===
    # Calculated from PM2.5 average using configured algorithm (US EPA or EU)
    # Stored at insert time for fast map queries
    # WHY STORE: Avoid recalculating for every map render request
    # WHY NOT JUST CACHE: Historical AQI queries need DB-level filtering
    aqi_value = Column(Float, nullable=True)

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

