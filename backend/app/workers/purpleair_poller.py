"""
PurpleAir Real-Time Polling Service (Bounding-Box Query)

🎯 WHAT THIS DOES:

Fetches real-time air quality data for every outdoor PurpleAir sensor inside
a configured lat/lon rectangle and stores it in the database.

ONE LINE: "Every 5 minutes: fetch every sensor in the configured area from PurpleAir, store data, auto-cleanup after DATA_RETENTION_DAYS (1 year)"

🎯 HOW IT WORKS:

Celery Beat (scheduler) → Every 5 minutes (configurable)
    ↓
poll_all_monitored_sensors() → Start polling cycle
    ↓
GET /v1/sensors?nwlat=...&nwlng=...&selat=...&selng=...&location_type=0&fields=...
    ↓
PurpleAir returns every outdoor sensor inside the box: [
  {"sensor_index": 12345, "name": "Downtown", "pm2.5_atm": 15.8, ...},
  {"sensor_index": 67890, "name": "Uptown", "pm2.5_atm": 18.2, ...},
  ...
]
    ↓
1. Parse: Each sensor JSON → ReadingCreate object
2. Lookup/auto-register: sensor_index → sensor_id (UUID), creating a new
   Sensor row automatically if this is the first time we've seen it
3. Insert: Bulk insert all readings
4. Cleanup: Delete readings older than DATA_RETENTION_DAYS (1 year, configurable)
5. Log: Results (count inserted, errors if any)
    ↓
Return summary: {"inserted": 15, "failed": 0, "errors": []}

🎯 TRANSPARENCY: Why This Design?

BOUNDING BOX:
  - One request fetches EVERY sensor in an area, with zero manual sensor
    management — no PurpleAir group to create or keep in sync
  - New community sensors that appear inside the box are picked up on their
    first poll automatically
  - Replaces the earlier Groups-API approach (manually-curated group),
    which silently missed sensors that were never added to the group —
    confirmed live on 2026-09-16: the bounding box picked up 2 Modiin
    sensors the old group never had

BULK INSERT:
  - Instead of: Insert 1 reading, sleep, insert another (slow)
  - We do: Collect all readings, insert in one batch (fast)
  - Scales from 5 sensors to 500 without performance hit

AUTO-CLEANUP:
  - Database never grows unbounded
  - Configurable retention window from config file

ERROR RESILIENCE:
  - If the bbox fetch fails: entire cycle retries in 5 minutes
  - Partial failures (one sensor bad data): caught in parsing
  - Cleanup failure doesn't stop polling

🎯 KEY ARCHITECTURAL DECISIONS:

Q: Why not keep MonitoredSensor / the admin monitor-sensor endpoints?
A: The bounding box already discovers every sensor in the area automatically.
   Those endpoints predate this and are no longer used by the poller.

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

from app.core.cache import cache, CacheKeys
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
    PURPLEAIR_BBOX_NWLAT,
    PURPLEAIR_BBOX_NWLNG,
    PURPLEAIR_BBOX_SELAT,
    PURPLEAIR_BBOX_SELNG,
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
    Fetches real-time air quality data from PurpleAir for every outdoor
    sensor inside a configured bounding box.

    BOUNDING-BOX FLOW:
    1. Fetch: GET /v1/sensors?nwlat=...&nwlng=...&selat=...&selng=...&fields=pm2.5,temperature,...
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
        Main polling orchestrator for the bounding-box sensor query.

        CALLED BY: Celery Beat scheduler (every 5 minutes, configurable)

        RETURNS:
        {
            "inserted": 15,        # Readings successfully created
            "failed": 0,           # Sensors with parse errors
            "errors": [],          # List of error details
            "timestamp": "2026-..."  # ISO timestamp of poll
        }

        FLOW:
        1. Validate: Check the bounding box is configured
        2. Fetch: Call PurpleAir for every sensor inside the box
        3. Parse: Transform each sensor into Reading objects
        4. Lookup/auto-register: Convert sensor_index → sensor_id (UUID)
        5. Insert: Bulk insert all readings
        6. Cleanup: Delete old data (if enabled)
        7. Return: Summary

        EXCEPTION HANDLING:
        - If the bbox fetch fails: returns error summary, will retry in 5 min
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
        if PURPLEAIR_BBOX_NWLAT <= PURPLEAIR_BBOX_SELAT or PURPLEAIR_BBOX_NWLNG >= PURPLEAIR_BBOX_SELNG:
            error_msg = (
                "PURPLEAIR_BBOX_* is not a valid rectangle! "
                "Set PURPLEAIR_BBOX_NWLAT/NWLNG/SELAT/SELNG in backend/.env"
            )
            logger.error(error_msg)
            results["errors"].append({"error": error_msg})
            return results

        try:
            async with AsyncSessionLocal() as session:
                # === Step 1: Fetch Every Sensor in the Bounding Box ===
                members = await self._fetch_sensors_in_bounds()

                if not members:
                    logger.info("No sensors found inside the configured bounding box")
                    return results

                logger.info(f"Fetched {len(members)} sensors in bounds")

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
                            # Auto-register the sensor from the live bounding-box
                            # result so the DB stays in sync with whatever
                            # PurpleAir sensors currently exist in the configured
                            # area (instead of silently skipping new ones).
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
                        try:
                            await cache.delete(CacheKeys.SENSORS_LIST)
                        except Exception as cache_err:
                            logger.warning(
                                f"Cache invalidation failed (non-fatal): {cache_err}"
                            )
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

    async def _fetch_sensors_in_bounds(self) -> list:
        """
        Fetch every outdoor sensor inside the configured bounding box.

        API ENDPOINT: GET /v1/sensors
        PARAMS: nwlat/nwlng/selat/selng (the rectangle), location_type=0
                (outdoor sensors only), fields=pm2.5,temperature,humidity,...

        HEADERS: X-API-Key (set in __init__)

        RETURNS: List of sensor objects from API
        Example:
        [
            {
                "sensor_index": 12345,
                "name": "Downtown Sensor",
                "pm2.5_atm": 15.8,
                "temperature": 72.5,
                "humidity": 45,
                ...
            },
            ...
        ]

        WHY THIS DESIGN:
        - One API call fetches EVERY sensor in the area (500ms rate limit)
        - Much faster than calling /v1/sensors/{id} for each sensor (100ms × N)
        - No manual sensor/group management — new sensors in the box are
          picked up automatically on their first poll

        RAISES:
        - httpx.HTTPError: Network/API errors (401, 500, etc)
        - ValueError: JSON parsing errors
        """
        url = f"{PURPLEAIR_API_BASE_URL}/sensors"
        params = {
            "fields": SELECTED_FIELDS,
            "location_type": 0,  # outdoor sensors only
            "nwlat": PURPLEAIR_BBOX_NWLAT,
            "nwlng": PURPLEAIR_BBOX_NWLNG,
            "selat": PURPLEAIR_BBOX_SELAT,
            "selng": PURPLEAIR_BBOX_SELNG,
        }

        try:
            response = await self.client.get(url, params=params)
            response.raise_for_status()  # Raises HTTPError on 4xx/5xx

            data = response.json()

            # PurpleAir API returns data as array of arrays with field order in "fields" key
            # Convert to array of objects
            fields = data.get("fields", [])
            raw_data = data.get("data", [])

            sensors = []
            for row in raw_data:
                sensor_obj = {}
                for i, field_name in enumerate(fields):
                    if i < len(row):
                        sensor_obj[field_name] = row[i]
                sensors.append(sensor_obj)

            logger.debug(f"Fetched {len(sensors)} sensors in bounds")
            return sensors

        except httpx.HTTPStatusError as e:
            if e.response.status_code == 401:
                logger.error("401 Unauthorized - Invalid API key")
            else:
                logger.error(f"HTTP {e.response.status_code}: {e.response.text}")
            raise
        except Exception as e:
            logger.error(f"Failed to fetch sensors in bounds: {e}")
            raise

    async def _cleanup_old_readings(self):
        """
        Delete readings older than DATA_RETENTION_DAYS.
        
        CALLED BY: poll_all_monitored_sensors() (after insert)
        
        WHY THIS METHOD:
        - Database never grows unbounded
        - Researchers always have a DATA_RETENTION_DAYS window (1 year)
        - Saves storage on paid servers
        - Runs automatically every poll cycle (if enabled)

        LOGIC:
        1. Calculate cutoff date: NOW - DATA_RETENTION_DAYS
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

        CALLED BY: poll_all_monitored_sensors() for each sensor in bounds

        INPUTS:
        - api_data: Single sensor object from the bounding-box query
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

        # === STEP 2b: Extract CF=1 Data (Channel A & B) — EPA correction input ===
        pm1_0_cf_1_a = api_data.get("pm1.0_cf_1_a")
        pm2_5_cf_1_a = api_data.get("pm2.5_cf_1_a")
        pm10_0_cf_1_a = api_data.get("pm10.0_cf_1_a")
        pm1_0_cf_1_b = api_data.get("pm1.0_cf_1_b")
        pm2_5_cf_1_b = api_data.get("pm2.5_cf_1_b")
        pm10_0_cf_1_b = api_data.get("pm10.0_cf_1_b")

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

        # CF=1 averages — input to the US EPA (Barkjohn) correction. Same
        # channel-health-aware combination logic as the atm averages above
        # (channel health is assessed from atm values; cf_1 is the same
        # physical channel, so the same health status applies).
        pm1_0_cf_1_avg = self._combined_or_avg(api_data.get("pm1.0_cf_1"), pm1_0_cf_1_a, pm1_0_cf_1_b, channel_a_status, channel_b_status)
        pm2_5_cf_1_avg = self._combined_or_avg(api_data.get("pm2.5_cf_1"), pm2_5_cf_1_a, pm2_5_cf_1_b, channel_a_status, channel_b_status)
        pm10_0_cf_1_avg = self._combined_or_avg(api_data.get("pm10.0_cf_1"), pm10_0_cf_1_a, pm10_0_cf_1_b, channel_a_status, channel_b_status)

        # Combined "temperature" is in °F; convert to °C if present.
        temperature_combined_f = api_data.get("temperature")
        temperature_combined = (
            (temperature_combined_f - 32) * 5 / 9 if temperature_combined_f is not None else None
        )
        temperature_avg = self._combined_or_avg(temperature_combined, temperature_a, temperature_b, channel_a_status, channel_b_status)
        humidity_avg = self._combined_or_avg(api_data.get("humidity"), humidity_a, humidity_b, channel_a_status, channel_b_status)
        pressure_avg = self._combined_or_avg(api_data.get("pressure"), pressure_a, pressure_b, channel_a_status, channel_b_status)

        # === STEP 7: Provisional AQI from the real-time reading ===
        # AQI is computed from RAW, uncorrected atm PM2.5 — verified live
        # against map.purpleair.com's "US EPA PM2.5 (AQI) 10-minute" layer
        # (see _compute_aqi's docstring). The site uses a 10-minute AVERAGE;
        # this bounding-box query only gives real-time values, so we refine
        # this with the 10-min window average in the polling loop (which has
        # DB access). This single-reading value is a safe fallback.
        aqi_value, aqi_category, aqi_color, pm2_5_corrected = self._compute_aqi(
            pm2_5_avg, pm2_5_cf_1_avg, humidity_avg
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
            pm1_0_cf_1_a=pm1_0_cf_1_a,
            pm2_5_cf_1_a=pm2_5_cf_1_a,
            pm10_0_cf_1_a=pm10_0_cf_1_a,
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
            pm1_0_cf_1_b=pm1_0_cf_1_b,
            pm2_5_cf_1_b=pm2_5_cf_1_b,
            pm10_0_cf_1_b=pm10_0_cf_1_b,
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
            pm1_0_cf_1=pm1_0_cf_1_avg,
            pm2_5_cf_1=pm2_5_cf_1_avg,
            pm10_0_cf_1=pm10_0_cf_1_avg,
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

    def _compute_aqi(
        self,
        pm2_5_atm: Optional[float],
        pm2_5_cf1: Optional[float],
        humidity: Optional[float],
    ):
        """
        Compute (aqi_value, aqi_category, aqi_color, pm2_5_corrected).

        VERIFIED against the live map.purpleair.com "US EPA PM2.5 (AQI)
        10-minute" layer (2026-09-16, two real Modiin sensors): its displayed
        AQI matches EPA breakpoints applied to RAW, uncorrected PM2.5 almost
        exactly (predicted 58/60 from raw atm vs. 58/60 shown on the site),
        while the Barkjohn-corrected value was off by a full AQI category
        (predicted ~42-44 "Good" vs. the site's 58 "Moderate"). So despite the
        "US EPA" naming suggesting the Barkjohn correction, the live map does
        NOT apply it — AQI is computed straight from raw atm PM2.5.
        pm2_5_corrected is still computed and stored (from CF=1 + humidity)
        as reference/diagnostic data (e.g. for a future researcher view), but
        is intentionally NOT used to drive aqi_value or the public PM2.5
        display. Re-verify with backend/compare_purpleair_aqi.ipynb if you
        ever revisit this — don't trust a code comment over live data again.
        """
        algorithm = get_aqi_algorithm()
        pm2_5_corrected = (
            apply_epa_correction(pm2_5_cf1, humidity)
            if algorithm == AQIAlgorithm.US_EPA else None
        )
        aqi_input = pm2_5_atm

        if aqi_input is None:
            return None, None, None, pm2_5_corrected
        try:
            aqi_value, aqi_category_enum = calculate_aqi(aqi_input, algorithm)
            return aqi_value, aqi_category_enum.value, get_aqi_color(aqi_value), pm2_5_corrected
        except Exception as e:
            logger.warning(f"AQI calculation failed for PM2.5={aqi_input}: {e}")
            return None, None, None, pm2_5_corrected

    async def _finalize_window_aqi(self, reading) -> None:
        """
        Replace the provisional (single-reading) AQI with one based on the
        10-minute window average of RAW atm PM2.5, matching what
        map.purpleair.com's "US EPA PM2.5 (AQI) 10-minute" layer actually
        shows (verified against live data — see _compute_aqi's docstring).

        Also averages CF=1 PM2.5 and humidity over the same window to produce
        a windowed pm2_5_corrected value (diagnostic only, not used for AQI).

        Uses its OWN session so a read failure can't poison the insert's
        transaction.
        """
        cutoff = datetime.now(timezone.utc) - timedelta(minutes=10)
        async with AsyncSessionLocal() as read_session:
            repo = ReadingRepository(read_session)
            recent = await repo.get_recent_pm25_window_samples(reading.sensor_id, cutoff)

        atm_samples = [row.pm2_5 for row in recent if row.pm2_5 is not None]
        if reading.pm2_5 is not None:
            atm_samples.append(reading.pm2_5)
        atm_window_avg = sum(atm_samples) / len(atm_samples) if atm_samples else None

        cf1_samples = [row.pm2_5_cf_1 for row in recent if row.pm2_5_cf_1 is not None]
        if reading.pm2_5_cf_1 is not None:
            cf1_samples.append(reading.pm2_5_cf_1)
        cf1_window_avg = sum(cf1_samples) / len(cf1_samples) if cf1_samples else None

        rh_samples = [row.humidity for row in recent if row.humidity is not None]
        if reading.humidity is not None:
            rh_samples.append(reading.humidity)
        rh_window_avg = sum(rh_samples) / len(rh_samples) if rh_samples else None

        if atm_window_avg is None and cf1_window_avg is None:
            return  # nothing to average; keep the provisional value

        reading.pm2_5_10min = atm_window_avg if atm_window_avg is not None else reading.pm2_5
        aqi_value, aqi_category, aqi_color, pm2_5_corrected = self._compute_aqi(
            atm_window_avg if atm_window_avg is not None else reading.pm2_5,
            cf1_window_avg,
            rh_window_avg if rh_window_avg is not None else reading.humidity,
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
