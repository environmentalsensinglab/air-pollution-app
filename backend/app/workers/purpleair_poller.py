"""
PurpleAir Real-Time Polling Service (Groups API)

🎯 WHAT THIS DOES:

Fetches real-time air quality data from PurpleAir Groups API for all monitored
sensors and stores it in the database.

ONE LINE: "Every 5 minutes: fetch all group members from PurpleAir, store data, auto-cleanup 7 days"

🎯 HOW IT WORKS:

Celery Beat (scheduler) → Every 5 minutes (configurable)
    ↓
poll_all_monitored_sensors() → Start polling cycle
    ↓
GROUPS API: GET /v1/groups/{PURPLEAIR_MONITORING_GROUP_ID}/members?fields=...
    ↓
PurpleAir returns: [
  {"sensor_index": 12345, "name": "Downtown", "pm2.5": 15.8, ...},
  {"sensor_index": 67890, "name": "Uptown", "pm2.5": 18.2, ...},
  ...
]
    ↓
1. Parse: Each member JSON → ReadingCreate object
2. Lookup: Convert sensor_index → sensor_id (UUID) from Sensor table
3. Insert: Bulk insert all readings
4. Cleanup: Delete readings older than 7 days (configurable)
5. Log: Results (count inserted, errors if any)
    ↓
Return summary: {"inserted": 15, "failed": 0, "errors": []}

🎯 TRANSPARENCY: Why This Design?

GROUPS API:
  - PurpleAir manages the group server-side (add/remove members in web UI)
  - We fetch ALL members in ONE request (500ms rate limit)
  - vs per-sensor approach (100ms × N = slower for many sensors)
  - Production-standard for managing sensor collections

BULK INSERT:
  - Instead of: Insert 1 reading, sleep, insert another (slow)
  - We do: Collect all readings, insert in one batch (fast)
  - Scales from 5 sensors to 500 without performance hit

AUTO-CLEANUP:
  - Database never grows unbounded
  - Researchers always have 7-day window
  - Configurable from config file
  - Saves storage costs on paid servers

ERROR RESILIENCE:
  - If group fetch fails: entire cycle retries in 5 minutes
  - Partial failures (one sensor bad data): caught in parsing
  - Cleanup failure doesn't stop polling

🎯 KEY ARCHITECTURAL DECISIONS:

Q: Why not keep MonitoredSensor table?
A: Groups API already tracks members server-side. Table was redundant.
   Now we query PurpleAir directly for current members.

Q: Why bulk insert instead of one-by-one?
A: Performance. Inserting 100 readings at once is faster than 100 separate inserts.

Q: Why convert sensor_index to sensor_id?
A: Our Reading model references sensor_id (UUID) not sensor_index (integer from PurpleAir).
   Lookup: sensor_index (from API) → Sensor table → sensor_id (UUID) → create Reading

Q: Why keep AUTO_CLEANUP_ENABLED config?
A: Different use cases need different retention:
   - Research: might want 30 days
   - Production: maybe just 7 days (storage cost)
   - Testing: maybe 1 day
"""

import asyncio
import logging
from datetime import datetime, timedelta, timezone
from typing import Optional

import httpx
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.database import AsyncSessionLocal, engine
from app.core.purpleair_config import (
    API_REQUEST_TIMEOUT_SECONDS,
    AUTO_CLEANUP_ENABLED,
    DATA_RETENTION_DAYS,
    LOG_POLLING_ERRORS,
    LOG_POLLING_SUCCESS,
    POLLING_INTERVAL_SECONDS,
    PURPLEAIR_API_BASE_URL,
    PURPLEAIR_API_KEY,
    PURPLEAIR_MONITORING_GROUP_ID,
    RATE_LIMIT_DELAY_SECONDS,
    SENSOR_READ_KEYS,
    SELECTED_FIELDS,
    get_aqi_algorithm,
)
from app.models.reading import Reading
from app.models.sensor import Sensor
from app.repositories.reading import ReadingRepository
from app.repositories.sensor import SensorRepository
from app.schemas.reading import ReadingCreate
from app.services.aqi import AQIAlgorithm, apply_epa_correction, calculate_aqi, get_aqi_color
from app.services.sensor_health import assess_sensor_health

# Setup logging
logger = logging.getLogger(__name__)


class PurpleAirPoller:
    """
    Fetches real-time air quality data from PurpleAir Groups API.
    
    GROUPS API FLOW:
    1. Fetch: GET /v1/groups/{group_id}/members?fields=pm2.5,temperature,...
    2. Response: Array of sensor objects
    3. Parse: Each sensor → ReadingCreate object
    4. Bulk Insert: All readings at once (faster)
    5. Cleanup: Delete old data (if enabled)
    
    DESIGN: Stateless (all data passed as parameters, easy to parallelize)
    
    USAGE:
    poller = PurpleAirPoller()
    results = await poller.poll_all_monitored_sensors()
    # results: {"inserted": 15, "failed": 0, "errors": [...]}
    """

    def __init__(self):
        """Initialize HTTP client with PurpleAir auth headers"""
        # WHY persistent client: Reuses TCP connections, faster requests
        # NOTE: http2 is intentionally OFF. Enabling it requires the optional
        # 'h2' package; without it httpx raises ImportError at construction,
        # which previously crashed every poll before any API call was made.
        # HTTP/1.1 is perfectly fine for this workload.
        self.client = httpx.AsyncClient(
            headers={"X-API-Key": PURPLEAIR_API_KEY},
            timeout=API_REQUEST_TIMEOUT_SECONDS,
        )

    async def poll_all_monitored_sensors(self) -> dict:
        """
        Main polling orchestrator for Groups API.
        
        CALLED BY: Celery Beat scheduler (every 5 minutes, configurable)
        
        RETURNS:
        {
            "inserted": 15,        # Readings successfully created
            "failed": 0,           # Sensors with parse errors
            "errors": [],          # List of error details
            "timestamp": "2026-..."  # ISO timestamp of poll
        }
        
        FLOW:
        1. Validate: Check group_id is configured
        2. Fetch: Call Groups API to get all members
        3. Parse: Transform each member into Reading objects
        4. Lookup: Convert sensor_index → sensor_id (UUID)
        5. Insert: Bulk insert all readings
        6. Cleanup: Delete old data (if enabled)
        7. Return: Summary
        
        EXCEPTION HANDLING:
        - If Groups API fails: returns error summary, will retry in 5 min
        - If parsing fails for one sensor: skip it, continue with others
        - If cleanup fails: logs warning but doesn't fail entire operation
        """
        results = {
            "inserted": 0,
            "failed": 0,
            "errors": [],
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }

        # === Validation ===
        if not PURPLEAIR_MONITORING_GROUP_ID:
            error_msg = (
                "PURPLEAIR_MONITORING_GROUP_ID not configured! "
                "Set it in backend/app/core/purpleair_config.py"
            )
            logger.error(error_msg)
            results["errors"].append({"error": error_msg})
            return results

        try:
            async with AsyncSessionLocal() as session:
                # === Step 1: Fetch All Members from Group ===
                members = await self._fetch_group_members()
                
                if not members:
                    logger.info(
                        f"No members in group {PURPLEAIR_MONITORING_GROUP_ID}"
                    )
                    return results

                logger.info(f"Fetched {len(members)} members from group")

                # === Step 2: Parse Members & Lookup Sensor IDs ===
                readings_to_insert = []
                sensor_repo = SensorRepository(session)
                reading_repo = ReadingRepository(session)

                for member in members:
                    try:
                        # Get sensor_index from API response
                        sensor_index = member.get("sensor_index")
                        if not sensor_index:
                            logger.warning(
                                f"Member missing sensor_index: {member}"
                            )
                            results["failed"] += 1
                            continue

                        # Look up sensor_id (UUID) from sensor_index
                        sensor = await sensor_repo.get_by_provider_sensor_id(
                            int(sensor_index)
                        )

                        if not sensor:
                            # Auto-register the sensor from the live group member
                            # data so the DB stays in sync with PurpleAir group
                            # membership (instead of silently skipping it).
                            lat = member.get("latitude")
                            lon = member.get("longitude")
                            if lat is None or lon is None:
                                logger.warning(
                                    f"Sensor {sensor_index} has no lat/lon; skipping"
                                )
                                results["failed"] += 1
                                continue
                            sensor = await sensor_repo.create({
                                "provider": "PurpleAir",
                                "provider_sensor_id": int(sensor_index),
                                "name": member.get("name") or f"Sensor {sensor_index}",
                                "lat": float(lat),
                                "lon": float(lon),
                                "is_active": True,
                            })
                            logger.info(
                                f"Auto-registered new sensor {sensor_index} "
                                f"({member.get('name')})"
                            )

                        # Parse member data into ReadingCreate
                        reading = self._parse_purpleair_response(
                            member, sensor.id
                        )
                        # Refine AQI using the 10-minute window average of atm
                        # PM2.5 from recent readings (matches PurpleAir's map).
                        # Never let this optional refinement drop a reading — keep
                        # the provisional AQI if the window query fails.
                        try:
                            await self._finalize_window_aqi(reading)
                        except Exception as e:
                            logger.warning(
                                f"Window-average AQI failed for sensor "
                                f"{sensor_index}, using provisional: {e}"
                            )
                        readings_to_insert.append(reading)

                    except Exception as e:
                        logger.error(
                            f"Error parsing member {member.get('sensor_index')}: {e}"
                        )
                        results["failed"] += 1
                        results["errors"].append({
                            "sensor_index": member.get("sensor_index"),
                            "error": str(e),
                        })

                # === Step 3: Bulk Insert ===
                if readings_to_insert:
                    try:
                        inserted = await reading_repo.create_bulk(
                            readings_to_insert
                        )
                        results["inserted"] = len(inserted)
                        logger.info(f"Inserted {len(inserted)} readings")
                    except Exception as e:
                        logger.error(f"Bulk insert failed: {e}")
                        results["errors"].append({"error": f"Bulk insert: {e}"})
                        return results

        except Exception as e:
            logger.exception(f"Polling orchestration failed: {e}")
            results["errors"].append({"error": str(e)})
            return results

        # === Step 4: Cleanup Old Data ===
        if AUTO_CLEANUP_ENABLED:
            try:
                await self._cleanup_old_readings()
                logger.info(
                    f"Cleaned up readings older than {DATA_RETENTION_DAYS} days"
                )
            except Exception as e:
                logger.error(f"Cleanup failed (continuing anyway): {e}")

        logger.info(
            f"Poll cycle complete: "
            f"{results['inserted']} inserted, {results['failed']} failed"
        )
        return results

    async def _fetch_group_members(self) -> list:
        """
        Fetch all members from PurpleAir Group.
        
        API ENDPOINT: GET /v1/groups/{group_id}/members
        PARAMS: fields=pm2.5,temperature,humidity,... (what data we want)
        
        HEADERS: X-API-Key (set in __init__)
        
        RETURNS: List of member objects from API
        Example:
        [
            {
                "sensor_index": 12345,
                "name": "Downtown Sensor",
                "pm2.5": 15.8,
                "temperature": 72.5,
                "humidity": 45,
                ...
            },
            ...
        ]
        
        WHY THIS DESIGN:
        - One API call fetches ALL members (500ms rate limit)
        - Much faster than calling /v1/sensors/{id} for each sensor (100ms × N)
        - Server-side management: add/remove sensors in web UI, we just poll
        
        RAISES:
        - httpx.HTTPError: Network/API errors (401, 404, 500, etc)
        - ValueError: JSON parsing errors
        """
        url = f"{PURPLEAIR_API_BASE_URL}/groups/{PURPLEAIR_MONITORING_GROUP_ID}/members"
        params = {"fields": SELECTED_FIELDS}

        try:
            response = await self.client.get(url, params=params)
            response.raise_for_status()  # Raises HTTPError on 4xx/5xx

            data = response.json()

            # PurpleAir API returns data as array of arrays with field order in "fields" key
            # Convert to array of objects
            fields = data.get("fields", [])
            raw_data = data.get("data", [])

            members = []
            for row in raw_data:
                member_obj = {}
                for i, field_name in enumerate(fields):
                    if i < len(row):
                        member_obj[field_name] = row[i]
                members.append(member_obj)

            logger.debug(f"Fetched {len(members)} group members")
            return members

        except httpx.HTTPStatusError as e:
            if e.response.status_code == 401:
                logger.error("401 Unauthorized - Invalid API key")
            elif e.response.status_code == 404:
                logger.error(f"404 Not Found - Group {PURPLEAIR_MONITORING_GROUP_ID} not found")
            else:
                logger.error(f"HTTP {e.response.status_code}: {e.response.text}")
            raise
        except Exception as e:
            logger.error(f"Failed to fetch group members: {e}")
            raise

    async def _cleanup_old_readings(self):
        """
        Delete readings older than DATA_RETENTION_DAYS.
        
        CALLED BY: poll_all_monitored_sensors() (after insert)
        
        WHY THIS METHOD:
        - Database never grows unbounded
        - Researchers always have 7-day window
        - Saves storage on paid servers
        - Runs automatically every poll cycle (if enabled)
        
        LOGIC:
        1. Calculate cutoff date: NOW - 7 days
        2. Delete all readings with timestamp < cutoff
        3. Log how many deleted
        
        EXCEPTION HANDLING:
        - Doesn't raise - just logs warning
        - Failure here doesn't stop data ingestion
        """
        async with AsyncSessionLocal() as session:
            cutoff_date = datetime.now(timezone.utc) - timedelta(
                days=DATA_RETENTION_DAYS
            )
            
            stmt = delete(Reading).where(Reading.timestamp < cutoff_date)
            result = await session.execute(stmt)
            await session.commit()
            
            logger.info(
                f"Cleanup: Deleted {result.rowcount} readings older than "
                f"{DATA_RETENTION_DAYS} days (before {cutoff_date.isoformat()})"
            )

    def _parse_purpleair_response(
        self, api_data: dict, sensor_id: str
    ) -> ReadingCreate:
        """
        Transform PurpleAir API member object into ReadingCreate schema with dual-channel support.

        CALLED BY: poll_all_monitored_sensors() for each group member

        INPUTS:
        - api_data: Single member object from Groups API
        - sensor_id: Already looked up UUID (from Sensor table)

        DUAL-CHANNEL PROCESSING:
        PurpleAir format               → Reading format
        {
            "sensor_index": 12345,        (ignored - already looked up)
            "name": "Downtown",           (ignored - not needed)
            "pm2.5_atm_a": 15.8,         → pm2_5_atm_a: 15.8
            "pm2.5_atm_b": 16.2,         → pm2_5_atm_b: 16.2
            "pm2.5_atm": 16.0,           → comparison/validation
            "temperature_a": 72.5,       → temperature_a: 22.5 (converted!)
            "temperature_b": 73.0,       → temperature_b: 22.8 (converted!)
            "0.3_um_count_a": 1234,      → pm0_3_um_count_a: 1234
            ...
        }

        KEY TRANSFORMATIONS:

        1. Temperature: Fahrenheit → Celsius (for both A and B)
           Formula: (F - 32) * 5 / 9

        2. Field naming: "0.3_um_count_a" → "pm0_3_um_count_a"
           Why: Python doesn't allow leading numbers in variable names

        3. Channel Health Analysis:
           - Check if A/B values are present
           - Calculate disagreement percentage
           - Set channel status: "healthy", "error", "missing", "offline"

        4. Average Calculation:
           - If both A and B healthy: (A + B) / 2
           - If only A healthy: use A
           - If only B healthy: use B
           - If neither healthy: None

        5. AQI Calculation: From computed average PM2.5
           Algorithm: Configured in purpleair_config.py (US_EPA or EU)

        CHANNEL DISAGREEMENT DETECTION:
        - Calculate: abs(A - B) / mean(A, B) * 100
        - Threshold: 30% (configurable)
        - If exceeded: channel_disagreement = True

        RAISES:
        - ValueError: If required fields missing
        - TypeError: If field types unexpected
        """
        # === STEP 1: Extract Channel A Data ===
        pm1_0_atm_a = api_data.get("pm1.0_atm_a")
        pm2_5_atm_a = api_data.get("pm2.5_atm_a")
        pm10_0_atm_a = api_data.get("pm10.0_atm_a")
        temperature_f_a = api_data.get("temperature_a")
        humidity_a = api_data.get("humidity_a")
        pressure_a = api_data.get("pressure_a")

        # === STEP 2: Extract Channel B Data ===
        pm1_0_atm_b = api_data.get("pm1.0_atm_b")
        pm2_5_atm_b = api_data.get("pm2.5_atm_b")
        pm10_0_atm_b = api_data.get("pm10.0_atm_b")
        temperature_f_b = api_data.get("temperature_b")
        humidity_b = api_data.get("humidity_b")
        pressure_b = api_data.get("pressure_b")

        # === STEP 3: Convert Temperature F → C ===
        temperature_a = (
            (temperature_f_a - 32) * 5 / 9 if temperature_f_a is not None else None
        )
        temperature_b = (
            (temperature_f_b - 32) * 5 / 9 if temperature_f_b is not None else None
        )

        # === STEP 4: Channel Health Assessment ===
        channel_a_status = self._assess_channel_health(
            pm2_5_atm_a, temperature_a, humidity_a, "A"
        )
        channel_b_status = self._assess_channel_health(
            pm2_5_atm_b, temperature_b, humidity_b, "B"
        )

        # === STEP 5: Channel Disagreement Detection ===
        channel_disagreement = False
        channel_disagreement_percent = None

        if (pm2_5_atm_a is not None and pm2_5_atm_b is not None and
            channel_a_status == "healthy" and channel_b_status == "healthy"):
            # Calculate percentage difference between channels
            mean_pm25 = (pm2_5_atm_a + pm2_5_atm_b) / 2
            if mean_pm25 > 0:  # Avoid division by zero
                disagreement_percent = abs(pm2_5_atm_a - pm2_5_atm_b) / mean_pm25 * 100
                channel_disagreement_percent = disagreement_percent
                # 30% threshold as specified by user
                if disagreement_percent > 30:
                    channel_disagreement = True
                    logger.warning(
                        f"Channel disagreement detected for sensor {sensor_id}: "
                        f"A={pm2_5_atm_a:.1f}, B={pm2_5_atm_b:.1f} "
                        f"({disagreement_percent:.1f}% difference)"
                    )

        # === STEP 6: Calculate Averages ===
        # Prefer PurpleAir's OWN combined field (e.g. "pm2.5_atm") over a naive
        # (A+B)/2: when one channel is degraded, PurpleAir's combined value
        # reflects their confidence handling, which is what the website shows.
        # Fall back to our channel average only if the combined field is absent.
        pm1_0_avg = self._combined_or_avg(api_data.get("pm1.0_atm"), pm1_0_atm_a, pm1_0_atm_b, channel_a_status, channel_b_status)
        pm2_5_avg = self._combined_or_avg(api_data.get("pm2.5_atm"), pm2_5_atm_a, pm2_5_atm_b, channel_a_status, channel_b_status)
        pm10_0_avg = self._combined_or_avg(api_data.get("pm10.0_atm"), pm10_0_atm_a, pm10_0_atm_b, channel_a_status, channel_b_status)

        # Combined "temperature" is in °F; convert to °C if present.
        temperature_combined_f = api_data.get("temperature")
        temperature_combined = (
            (temperature_combined_f - 32) * 5 / 9 if temperature_combined_f is not None else None
        )
        temperature_avg = self._combined_or_avg(temperature_combined, temperature_a, temperature_b, channel_a_status, channel_b_status)
        humidity_avg = self._combined_or_avg(api_data.get("humidity"), humidity_a, humidity_b, channel_a_status, channel_b_status)
        pressure_avg = self._combined_or_avg(api_data.get("pressure"), pressure_a, pressure_b, channel_a_status, channel_b_status)

        # === STEP 7: Provisional AQI from the real-time atm average ===
        # AQI is computed from the RAW atm PM2.5 (no correction) — that's what
        # the PurpleAir site shows. The site uses a 10-minute AVERAGE of atm
        # PM2.5; the Groups /members API only gives real-time values, so we
        # refine this with the 10-min window average in the polling loop (which
        # has DB access). This single-reading value is a safe fallback.
        aqi_value, aqi_category, aqi_color, pm2_5_corrected = self._compute_aqi(
            pm2_5_avg, humidity_avg
        )

        # === STEP 7b: Derive overall sensor health / anomaly flag ===
        confidence = api_data.get("confidence")
        last_seen = api_data.get("last_seen")
        health_status, health_reason = assess_sensor_health(
            channel_a_status=channel_a_status,
            channel_b_status=channel_b_status,
            channel_disagreement=channel_disagreement,
            channel_disagreement_percent=channel_disagreement_percent,
            confidence=confidence,
            last_seen=last_seen,
            polling_interval_seconds=POLLING_INTERVAL_SECONDS,
        )

        # === STEP 8: Extract Particle Counts (Channel A) ===
        pm0_3_um_count_a = api_data.get("0.3_um_count_a")
        pm0_5_um_count_a = api_data.get("0.5_um_count_a")
        pm1_0_um_count_a = api_data.get("1.0_um_count_a")
        pm2_5_um_count_a = api_data.get("2.5_um_count_a")
        pm5_0_um_count_a = api_data.get("5.0_um_count_a")
        pm10_0_um_count_a = api_data.get("10.0_um_count_a")

        # === STEP 9: Extract Particle Counts (Channel B) ===
        pm0_3_um_count_b = api_data.get("0.3_um_count_b")
        pm0_5_um_count_b = api_data.get("0.5_um_count_b")
        pm1_0_um_count_b = api_data.get("1.0_um_count_b")
        pm2_5_um_count_b = api_data.get("2.5_um_count_b")
        pm5_0_um_count_b = api_data.get("5.0_um_count_b")
        pm10_0_um_count_b = api_data.get("10.0_um_count_b")

        # === STEP 10: Calculate Particle Count Averages ===
        pm0_3_um_count_avg = self._calculate_average(pm0_3_um_count_a, pm0_3_um_count_b, channel_a_status, channel_b_status)
        pm0_5_um_count_avg = self._calculate_average(pm0_5_um_count_a, pm0_5_um_count_b, channel_a_status, channel_b_status)
        pm1_0_um_count_avg = self._calculate_average(pm1_0_um_count_a, pm1_0_um_count_b, channel_a_status, channel_b_status)
        pm2_5_um_count_avg = self._calculate_average(pm2_5_um_count_a, pm2_5_um_count_b, channel_a_status, channel_b_status)
        pm5_0_um_count_avg = self._calculate_average(pm5_0_um_count_a, pm5_0_um_count_b, channel_a_status, channel_b_status)
        pm10_0_um_count_avg = self._calculate_average(pm10_0_um_count_a, pm10_0_um_count_b, channel_a_status, channel_b_status)

        # Create Reading object with all dual-channel fields
        reading_data = ReadingCreate(
            timestamp=datetime.now(timezone.utc),
            sensor_id=sensor_id,  # Already looked up UUID

            # === CHANNEL A DATA ===
            pm1_0_atm_a=pm1_0_atm_a,
            pm2_5_atm_a=pm2_5_atm_a,
            pm10_0_atm_a=pm10_0_atm_a,
            temperature_a=temperature_a,
            humidity_a=humidity_a,
            pressure_a=pressure_a,
            pm0_3_um_count_a=pm0_3_um_count_a,
            pm0_5_um_count_a=pm0_5_um_count_a,
            pm1_0_um_count_a=pm1_0_um_count_a,
            pm2_5_um_count_a=pm2_5_um_count_a,
            pm5_0_um_count_a=pm5_0_um_count_a,
            pm10_0_um_count_a=pm10_0_um_count_a,

            # === CHANNEL B DATA ===
            pm1_0_atm_b=pm1_0_atm_b,
            pm2_5_atm_b=pm2_5_atm_b,
            pm10_0_atm_b=pm10_0_atm_b,
            temperature_b=temperature_b,
            humidity_b=humidity_b,
            pressure_b=pressure_b,
            pm0_3_um_count_b=pm0_3_um_count_b,
            pm0_5_um_count_b=pm0_5_um_count_b,
            pm1_0_um_count_b=pm1_0_um_count_b,
            pm2_5_um_count_b=pm2_5_um_count_b,
            pm5_0_um_count_b=pm5_0_um_count_b,
            pm10_0_um_count_b=pm10_0_um_count_b,

            # === COMPUTED AVERAGES ===
            pm1_0=pm1_0_avg,
            pm2_5=pm2_5_avg,
            pm10_0=pm10_0_avg,
            pm2_5_10min=None,  # filled with the 10-min window average in the loop
            pm2_5_corrected=pm2_5_corrected,
            temperature_c=temperature_avg,
            humidity=humidity_avg,
            pressure=pressure_avg,
            pm0_3_um_count=pm0_3_um_count_avg,
            pm0_5_um_count=pm0_5_um_count_avg,
            pm1_0_um_count=pm1_0_um_count_avg,
            pm2_5_um_count=pm2_5_um_count_avg,
            pm5_0_um_count=pm5_0_um_count_avg,
            pm10_0_um_count=pm10_0_um_count_avg,

            # === CHANNEL HEALTH ===
            channel_a_status=channel_a_status,
            channel_b_status=channel_b_status,
            channel_disagreement=channel_disagreement,
            channel_disagreement_percent=channel_disagreement_percent,
            confidence=confidence,
            health_status=health_status,
            health_reason=health_reason,

            # === AQI (calculated from average PM2.5) ===
            aqi_value=aqi_value,
            aqi_category=aqi_category,
            aqi_color=aqi_color,
        )

        return reading_data

    def _assess_channel_health(
        self, pm2_5: Optional[float], temperature: Optional[float], humidity: Optional[float], channel_name: str
    ) -> str:
        """
        Assess the health status of an individual channel.

        INPUTS:
        - pm2_5: PM2.5 value from the channel
        - temperature: Temperature value from the channel
        - humidity: Humidity value from the channel
        - channel_name: "A" or "B" (for logging)

        RETURNS:
        - "healthy": All key sensors reporting reasonable values
        - "missing": No data from this channel
        - "error": Data present but appears erroneous

        HEALTH CRITERIA:
        - PM2.5: Must be present and 0 <= value <= 1000 μg/m³
        - Temperature: If present, must be -40 <= value <= 80 °C
        - Humidity: If present, must be 0 <= value <= 100 %

        NOTE: This is basic validation. Advanced outlier detection
              (comparing against other sensors) happens in the health monitor service.
        """
        # Check if channel is completely missing
        if pm2_5 is None and temperature is None and humidity is None:
            logger.debug(f"Channel {channel_name}: No data (offline)")
            return "missing"

        # Check PM2.5 range (primary air quality sensor)
        if pm2_5 is not None:
            if pm2_5 < 0 or pm2_5 > 1000:  # Extreme values indicate sensor error
                logger.warning(f"Channel {channel_name}: PM2.5 out of range: {pm2_5}")
                return "error"

        # Check temperature range
        if temperature is not None:
            if temperature < -40 or temperature > 80:  # Celsius range
                logger.warning(f"Channel {channel_name}: Temperature out of range: {temperature}°C")
                return "error"

        # Check humidity range
        if humidity is not None:
            if humidity < 0 or humidity > 100:
                logger.warning(f"Channel {channel_name}: Humidity out of range: {humidity}%")
                return "error"

        # All checks passed
        return "healthy"

    def _compute_aqi(self, pm2_5_base: Optional[float], humidity: Optional[float]):
        """
        Compute (aqi_value, aqi_category, aqi_color, pm2_5_corrected) from a
        base PM2.5 (µg/m³).

        IMPORTANT: validated against the PurpleAir site (see compare notebook),
        the AQI is computed from the RAW atm PM2.5 with NO humidity correction —
        that is what the site shows. The Barkjohn-corrected value is still
        computed and stored for reference/diagnostics, but is NOT fed into AQI.
        """
        if pm2_5_base is None:
            return None, None, None, None
        algorithm = get_aqi_algorithm()
        # Kept for reference only (not used for AQI).
        pm2_5_corrected = (
            apply_epa_correction(pm2_5_base, humidity)
            if algorithm == AQIAlgorithm.US_EPA else None
        )
        try:
            aqi_value, aqi_category_enum = calculate_aqi(pm2_5_base, algorithm)
            return aqi_value, aqi_category_enum.value, get_aqi_color(aqi_value), pm2_5_corrected
        except Exception as e:
            logger.warning(f"AQI calculation failed for PM2.5={pm2_5_base}: {e}")
            return None, None, None, pm2_5_corrected

    async def _finalize_window_aqi(self, reading) -> None:
        """
        Replace the provisional (single-reading) AQI with one based on the
        10-minute window average of atm PM2.5, matching PurpleAir's map.

        PurpleAir's site shows the AQI of the ~10-minute average of RAW atm
        PM2.5 (no humidity correction). The Groups /members API has no
        pre-averaged field, so we average the recent stored atm readings
        (column `pm2_5`) together with this new reading, then recompute the AQI
        from that average.

        Uses its OWN session so a read failure can't poison the insert's
        transaction.
        """
        cutoff = datetime.now(timezone.utc) - timedelta(minutes=10)
        async with AsyncSessionLocal() as read_session:
            repo = ReadingRepository(read_session)
            recent = await repo.get_recent_atm_pm25(reading.sensor_id, cutoff)

        samples = [v for v in recent if v is not None]
        if reading.pm2_5 is not None:
            samples.append(reading.pm2_5)
        if not samples:
            return  # nothing to average; keep the provisional value

        window_avg = sum(samples) / len(samples)
        reading.pm2_5_10min = window_avg
        aqi_value, aqi_category, aqi_color, pm2_5_corrected = self._compute_aqi(
            window_avg, reading.humidity
        )
        if aqi_value is not None:
            reading.aqi_value = aqi_value
            reading.aqi_category = aqi_category
            reading.aqi_color = aqi_color
        reading.pm2_5_corrected = pm2_5_corrected

    def _combined_or_avg(
        self, combined: Optional[float],
        value_a: Optional[float], value_b: Optional[float],
        status_a: str, status_b: str,
    ) -> Optional[float]:
        """
        Use PurpleAir's combined field value when present (matches the website),
        otherwise fall back to our own channel average.
        """
        if combined is not None:
            return combined
        return self._calculate_average(value_a, value_b, status_a, status_b)

    def _calculate_average(
        self, value_a: Optional[float], value_b: Optional[float],
        status_a: str, status_b: str
    ) -> Optional[float]:
        """
        Calculate average of two channel values, considering health status.

        STRATEGY (as specified by user):
        - If both channels healthy: simple average (A + B) / 2
        - If only one channel healthy: use that value
        - If neither channel healthy: return None

        INPUTS:
        - value_a: Value from Channel A
        - value_b: Value from Channel B
        - status_a: Health status of Channel A
        - status_b: Health status of Channel B

        RETURNS:
        - Averaged value or single healthy value or None
        """
        a_healthy = status_a == "healthy" and value_a is not None
        b_healthy = status_b == "healthy" and value_b is not None

        if a_healthy and b_healthy:
            return (value_a + value_b) / 2
        elif a_healthy:
            return value_a
        elif b_healthy:
            return value_b
        else:
            return None

    async def close(self):
        """Clean up HTTP client connection"""
        await self.client.aclose()
