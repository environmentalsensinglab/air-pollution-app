"""
Sensor Health Monitoring Service

This service implements comprehensive health monitoring for PurpleAir sensors
including dual-channel validation, outlier detection, and sensor availability checks.

KEY FEATURES:
- Dual-channel disagreement detection (>30% threshold)
- Statistical outlier detection (comparing against other active sensors)
- Missing data detection (channels not reporting)
- Sensor offline detection (based on last_seen timestamp)
- Alert generation and severity classification

USAGE:
    monitor = SensorHealthMonitor(session)

    # Check health of a single reading
    health_status = await monitor.analyze_reading_health(reading_data, sensor_id)

    # Check all readings from latest poll
    alerts = await monitor.monitor_latest_readings()

INTEGRATION:
Called by the PurpleAir poller after each poll cycle to detect issues
and generate alerts for the email notification system.
"""

import logging
import statistics
from datetime import datetime, timedelta
from typing import Dict, List, Optional, Tuple
from uuid import UUID

from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.reading import Reading
from app.models.sensor import Sensor

logger = logging.getLogger(__name__)


class HealthStatus:
    """Health status constants"""
    HEALTHY = "healthy"
    WARNING = "warning"
    ERROR = "error"
    MISSING = "missing"
    OFFLINE = "offline"


class AlertSeverity:
    """Alert severity levels"""
    INFO = "info"
    WARNING = "warning"
    CRITICAL = "critical"


class SensorHealthIssue:
    """Represents a detected health issue with a sensor"""

    def __init__(
        self,
        sensor_id: UUID,
        issue_type: str,
        severity: str,
        message: str,
        details: Dict = None,
        timestamp: datetime = None
    ):
        self.sensor_id = sensor_id
        self.issue_type = issue_type
        self.severity = severity
        self.message = message
        self.details = details or {}
        self.timestamp = timestamp or datetime.utcnow()


class SensorHealthMonitor:
    """
    Comprehensive health monitoring for PurpleAir sensors.

    Implements multiple health check algorithms:
    1. Channel disagreement detection
    2. Outlier detection (statistical)
    3. Missing data detection
    4. Sensor offline detection
    """

    # Configuration constants
    CHANNEL_DISAGREEMENT_THRESHOLD = 30.0  # Percent difference threshold
    OUTLIER_STD_DEVIATIONS = 3.0  # Standard deviations for outlier detection
    SENSOR_OFFLINE_MINUTES = 15  # Minutes since last_seen to consider offline
    MIN_SENSORS_FOR_OUTLIER_DETECTION = 3  # Need at least N sensors to detect outliers

    def __init__(self, session: AsyncSession):
        self.session = session

    async def analyze_reading_health(
        self, reading_data: Dict, sensor_id: UUID
    ) -> List[SensorHealthIssue]:
        """
        Analyze health of a single sensor reading.

        Args:
            reading_data: Raw data from PurpleAir API
            sensor_id: UUID of the sensor

        Returns:
            List of health issues detected (empty if healthy)
        """
        issues = []

        # 1. Check channel disagreement
        channel_issues = await self._check_channel_disagreement(reading_data, sensor_id)
        issues.extend(channel_issues)

        # 2. Check for missing data
        missing_issues = await self._check_missing_data(reading_data, sensor_id)
        issues.extend(missing_issues)

        # 3. Check if sensor is offline
        offline_issues = await self._check_sensor_offline(reading_data, sensor_id)
        issues.extend(offline_issues)

        return issues

    async def monitor_latest_readings(self, hours_back: int = 1) -> List[SensorHealthIssue]:
        """
        Monitor all sensors for health issues in recent readings.

        Args:
            hours_back: How many hours of data to analyze

        Returns:
            List of all health issues detected across all sensors
        """
        issues = []

        # Get all recent readings
        cutoff_time = datetime.utcnow() - timedelta(hours=hours_back)

        stmt = (
            select(Reading)
            .options(selectinload(Reading.sensor))
            .where(Reading.timestamp >= cutoff_time)
            .order_by(Reading.timestamp.desc())
        )

        result = await self.session.execute(stmt)
        readings = result.scalars().all()

        if not readings:
            logger.info("No recent readings found for health monitoring")
            return issues

        logger.info(f"Monitoring health of {len(readings)} recent readings")

        # Group readings by sensor for analysis
        sensor_readings = {}
        for reading in readings:
            sensor_id = reading.sensor_id
            if sensor_id not in sensor_readings:
                sensor_readings[sensor_id] = []
            sensor_readings[sensor_id].append(reading)

        # Analyze each sensor's readings
        for sensor_id, sensor_reading_list in sensor_readings.items():
            # Get latest reading for this sensor
            latest_reading = max(sensor_reading_list, key=lambda r: r.timestamp)

            # Convert reading to dict format for analysis
            reading_data = self._reading_to_dict(latest_reading)

            # Analyze this sensor's health
            sensor_issues = await self.analyze_reading_health(reading_data, sensor_id)
            issues.extend(sensor_issues)

        # Perform cross-sensor outlier detection
        outlier_issues = await self._detect_outliers(readings)
        issues.extend(outlier_issues)

        logger.info(f"Health monitoring complete: {len(issues)} issues detected")
        return issues

    async def _check_channel_disagreement(
        self, reading_data: Dict, sensor_id: UUID
    ) -> List[SensorHealthIssue]:
        """
        Check if channels A and B disagree beyond threshold.

        User specified 30%+ threshold for channel disagreement.
        """
        issues = []

        pm2_5_a = reading_data.get("pm2.5_atm_a")
        pm2_5_b = reading_data.get("pm2.5_atm_b")

        if pm2_5_a is None or pm2_5_b is None:
            # Can't check disagreement if either channel missing
            return issues

        if pm2_5_a == 0 and pm2_5_b == 0:
            # Both channels reading zero - no disagreement
            return issues

        # Calculate percentage difference
        mean_pm25 = (pm2_5_a + pm2_5_b) / 2
        if mean_pm25 == 0:
            return issues

        disagreement_percent = abs(pm2_5_a - pm2_5_b) / mean_pm25 * 100

        if disagreement_percent > self.CHANNEL_DISAGREEMENT_THRESHOLD:
            # Determine severity based on magnitude of disagreement
            if disagreement_percent > 50:
                severity = AlertSeverity.CRITICAL
            else:
                severity = AlertSeverity.WARNING

            issue = SensorHealthIssue(
                sensor_id=sensor_id,
                issue_type="channel_disagreement",
                severity=severity,
                message=f"Channels A and B disagree by {disagreement_percent:.1f}%",
                details={
                    "pm2_5_a": pm2_5_a,
                    "pm2_5_b": pm2_5_b,
                    "disagreement_percent": disagreement_percent,
                    "threshold": self.CHANNEL_DISAGREEMENT_THRESHOLD
                }
            )
            issues.append(issue)

        return issues

    async def _check_missing_data(
        self, reading_data: Dict, sensor_id: UUID
    ) -> List[SensorHealthIssue]:
        """
        Check for missing critical data from sensor channels.
        """
        issues = []

        # Check if Channel A is completely missing
        a_fields = ["pm2.5_atm_a", "temperature_a", "humidity_a"]
        a_present = any(reading_data.get(field) is not None for field in a_fields)

        # Check if Channel B is completely missing
        b_fields = ["pm2.5_atm_b", "temperature_b", "humidity_b"]
        b_present = any(reading_data.get(field) is not None for field in b_fields)

        if not a_present:
            issue = SensorHealthIssue(
                sensor_id=sensor_id,
                issue_type="channel_missing",
                severity=AlertSeverity.WARNING,
                message="Channel A not reporting any data",
                details={"missing_channel": "A", "checked_fields": a_fields}
            )
            issues.append(issue)

        if not b_present:
            issue = SensorHealthIssue(
                sensor_id=sensor_id,
                issue_type="channel_missing",
                severity=AlertSeverity.WARNING,
                message="Channel B not reporting any data",
                details={"missing_channel": "B", "checked_fields": b_fields}
            )
            issues.append(issue)

        if not a_present and not b_present:
            # Both channels missing - critical issue
            issue = SensorHealthIssue(
                sensor_id=sensor_id,
                issue_type="sensor_no_data",
                severity=AlertSeverity.CRITICAL,
                message="Sensor not reporting any data from either channel",
                details={"missing_channels": ["A", "B"]}
            )
            issues.append(issue)

        return issues

    async def _check_sensor_offline(
        self, reading_data: Dict, sensor_id: UUID
    ) -> List[SensorHealthIssue]:
        """
        Check if sensor appears to be offline based on last_seen timestamp.
        """
        issues = []

        last_seen = reading_data.get("last_seen")
        if last_seen is None:
            # No last_seen data available
            return issues

        # Convert Unix timestamp to datetime
        try:
            last_seen_dt = datetime.fromtimestamp(last_seen)
            time_since_last_seen = datetime.utcnow() - last_seen_dt
            minutes_offline = time_since_last_seen.total_seconds() / 60

            if minutes_offline > self.SENSOR_OFFLINE_MINUTES:
                # Determine severity based on how long offline
                if minutes_offline > 60:  # More than 1 hour
                    severity = AlertSeverity.CRITICAL
                else:
                    severity = AlertSeverity.WARNING

                issue = SensorHealthIssue(
                    sensor_id=sensor_id,
                    issue_type="sensor_offline",
                    severity=severity,
                    message=f"Sensor has been offline for {minutes_offline:.0f} minutes",
                    details={
                        "last_seen": last_seen_dt.isoformat(),
                        "minutes_offline": minutes_offline,
                        "threshold_minutes": self.SENSOR_OFFLINE_MINUTES
                    }
                )
                issues.append(issue)

        except (ValueError, OSError) as e:
            logger.warning(f"Invalid last_seen timestamp {last_seen}: {e}")

        return issues

    async def _detect_outliers(self, readings: List[Reading]) -> List[SensorHealthIssue]:
        """
        Detect sensors with values that are statistical outliers compared to others.

        Uses z-score method: if |value - mean| > 3 * std_dev, consider outlier.
        """
        issues = []

        if len(readings) < self.MIN_SENSORS_FOR_OUTLIER_DETECTION:
            logger.debug(f"Need at least {self.MIN_SENSORS_FOR_OUTLIER_DETECTION} sensors for outlier detection")
            return issues

        # Group readings by sensor to get latest value for each
        sensor_latest = {}
        for reading in readings:
            sensor_id = reading.sensor_id
            if (sensor_id not in sensor_latest or
                reading.timestamp > sensor_latest[sensor_id].timestamp):
                sensor_latest[sensor_id] = reading

        # Extract PM2.5 values for statistical analysis
        pm25_values = []
        sensor_pm25_map = {}

        for sensor_id, reading in sensor_latest.items():
            if reading.pm2_5 is not None and reading.pm2_5 > 0:
                pm25_values.append(reading.pm2_5)
                sensor_pm25_map[sensor_id] = reading.pm2_5

        if len(pm25_values) < self.MIN_SENSORS_FOR_OUTLIER_DETECTION:
            return issues

        # Calculate statistics
        try:
            mean_pm25 = statistics.mean(pm25_values)
            std_pm25 = statistics.stdev(pm25_values)

            if std_pm25 == 0:
                # All sensors have same reading - no outliers
                return issues

            # Check each sensor for outlier status
            for sensor_id, pm25_value in sensor_pm25_map.items():
                z_score = abs(pm25_value - mean_pm25) / std_pm25

                if z_score > self.OUTLIER_STD_DEVIATIONS:
                    # Determine if high or low outlier
                    outlier_type = "high" if pm25_value > mean_pm25 else "low"

                    # High outliers more concerning than low ones
                    severity = AlertSeverity.WARNING
                    if outlier_type == "high" and z_score > 5.0:
                        severity = AlertSeverity.CRITICAL

                    issue = SensorHealthIssue(
                        sensor_id=sensor_id,
                        issue_type="statistical_outlier",
                        severity=severity,
                        message=f"PM2.5 reading ({pm25_value:.1f}) is a {outlier_type} outlier (z-score: {z_score:.1f})",
                        details={
                            "pm25_value": pm25_value,
                            "mean_pm25": mean_pm25,
                            "std_pm25": std_pm25,
                            "z_score": z_score,
                            "outlier_type": outlier_type,
                            "threshold": self.OUTLIER_STD_DEVIATIONS,
                            "total_sensors": len(pm25_values)
                        }
                    )
                    issues.append(issue)

        except statistics.StatisticsError as e:
            logger.warning(f"Statistical analysis failed: {e}")

        return issues

    def _reading_to_dict(self, reading: Reading) -> Dict:
        """
        Convert Reading model to dictionary for analysis.
        """
        return {
            "pm2.5_atm_a": reading.pm2_5_atm_a,
            "pm2.5_atm_b": reading.pm2_5_atm_b,
            "pm2.5": reading.pm2_5,
            "temperature_a": reading.temperature_a,
            "temperature_b": reading.temperature_b,
            "temperature": reading.temperature_c,
            "humidity_a": reading.humidity_a,
            "humidity_b": reading.humidity_b,
            "humidity": reading.humidity,
            "last_seen": None,  # Not stored in Reading model
            "timestamp": reading.timestamp,
        }

    async def get_sensor_health_summary(self, sensor_id: UUID, hours: int = 24) -> Dict:
        """
        Get health summary for a specific sensor over time period.

        Args:
            sensor_id: UUID of sensor to analyze
            hours: Number of hours of data to analyze

        Returns:
            Dictionary with health summary statistics
        """
        cutoff_time = datetime.utcnow() - timedelta(hours=hours)

        # Get all readings for this sensor in time period
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= cutoff_time)
            .order_by(Reading.timestamp.desc())
        )

        result = await self.session.execute(stmt)
        readings = result.scalars().all()

        if not readings:
            return {
                "sensor_id": str(sensor_id),
                "status": "no_data",
                "readings_count": 0,
                "time_period_hours": hours
            }

        # Calculate health statistics
        total_readings = len(readings)
        disagreement_count = sum(1 for r in readings if r.channel_disagreement)
        healthy_a_count = sum(1 for r in readings if r.channel_a_status == "healthy")
        healthy_b_count = sum(1 for r in readings if r.channel_b_status == "healthy")

        latest_reading = readings[0]  # Already ordered by timestamp desc

        # Determine overall status
        if disagreement_count > total_readings * 0.5:  # >50% disagreement
            overall_status = "critical"
        elif disagreement_count > total_readings * 0.2:  # >20% disagreement
            overall_status = "warning"
        elif healthy_a_count < total_readings * 0.8 or healthy_b_count < total_readings * 0.8:
            overall_status = "warning"  # <80% healthy readings
        else:
            overall_status = "healthy"

        return {
            "sensor_id": str(sensor_id),
            "status": overall_status,
            "readings_count": total_readings,
            "time_period_hours": hours,
            "channel_disagreement_rate": disagreement_count / total_readings,
            "channel_a_healthy_rate": healthy_a_count / total_readings,
            "channel_b_healthy_rate": healthy_b_count / total_readings,
            "latest_reading_time": latest_reading.timestamp.isoformat(),
            "latest_pm25": latest_reading.pm2_5,
            "latest_channel_status": {
                "a": latest_reading.channel_a_status,
                "b": latest_reading.channel_b_status,
                "disagreement": latest_reading.channel_disagreement
            }
        }