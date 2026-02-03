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
from datetime import datetime, timedelta
from typing import Optional

import httpx
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.database import AsyncSessionLocal, async_engine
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
from app.services.aqi import calculate_aqi, get_aqi_color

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
        self.client = httpx.AsyncClient(
            headers={"X-API-Key": PURPLEAIR_API_KEY},
            timeout=API_REQUEST_TIMEOUT_SECONDS,
            http2=True,  # HTTP/2 for better performance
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
            "timestamp": datetime.utcnow().isoformat(),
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
                            str(sensor_index)
                        )
                        
                        if not sensor:
                            logger.warning(
                                f"Sensor {sensor_index} not found in DB "
                                f"(not yet added to Sensors table)"
                            )
                            results["failed"] += 1
                            continue

                        # Parse member data into ReadingCreate
                        reading = self._parse_purpleair_response(
                            member, sensor.id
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
                        reading_repo = ReadingRepository(session)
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
            
            # PurpleAir API wraps members in "members" key
            members = data.get("members", [])
            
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
            cutoff_date = datetime.utcnow() - timedelta(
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
        Transform PurpleAir API member object into ReadingCreate schema.
        
        CALLED BY: poll_all_monitored_sensors() for each group member
        
        INPUTS:
        - api_data: Single member object from Groups API
        - sensor_id: Already looked up UUID (from Sensor table)
        
        TRANSFORMATION:
        PurpleAir format             → Reading format
        {
            "sensor_index": 12345,      (ignored - already looked up)
            "name": "Downtown",         (ignored - not needed)
            "pm1.0": 12.5,             → pm1_0: 12.5
            "pm2.5": 15.8,             → pm2_5: 15.8
            "temperature": 72.5,       → temperature_c: 22.5 (converted!)
            "0.3_um_count": 1234,      → pm0_3_um_count: 1234
            ...
        }
        
        KEY TRANSFORMATIONS:
        
        1. Temperature: Fahrenheit → Celsius
           Formula: (F - 32) * 5 / 9
           Why: Our schema uses Celsius for consistency across regions
           
        2. Field naming: "0.3_um_count" → "pm0_3_um_count"
           Why: Python doesn't allow leading numbers in variable names
           
        3. Null handling: Missing fields become None
           Why: Some sensors don't report all fields
           
        4. timestamp = NOW (when we fetched)
           Why: We care when WE received the data, not the sensor's last transmission
           
        5. AQI Calculation: PM2.5 → AQI value, category, color
           Why: Pre-calculated for fast map rendering
           Algorithm: Configured in purpleair_config.py (US_EPA or EU)
        
        RAISES:
        - ValueError: If required fields missing
        - TypeError: If field types unexpected
        """
        # Convert Fahrenheit → Celsius if temperature exists
        temperature_f = api_data.get("temperature")
        temperature_c = (
            (temperature_f - 32) * 5 / 9 if temperature_f is not None else None
        )

        # Get PM2.5 for AQI calculation
        pm2_5 = api_data.get("pm2.5")
        
        # Calculate AQI using configured algorithm (US_EPA or EU)
        # This is done at insert time for fast map queries
        aqi_value = None
        aqi_category = None
        aqi_color = None
        
        if pm2_5 is not None:
            try:
                algorithm = get_aqi_algorithm()
                aqi_value, aqi_category_enum = calculate_aqi(pm2_5, algorithm)
                aqi_category = aqi_category_enum.value  # Convert enum to string
                aqi_color = get_aqi_color(aqi_value)
            except Exception as e:
                # AQI calculation failed - log but don't fail the reading
                logger.warning(f"AQI calculation failed for PM2.5={pm2_5}: {e}")

        # Create Reading object with all fields from API
        reading_data = ReadingCreate(
            timestamp=datetime.utcnow(),
            sensor_id=sensor_id,  # Already looked up UUID
            # PM concentration (µg/m³)
            pm1_0=api_data.get("pm1.0"),
            pm2_5=pm2_5,
            pm10_0=api_data.get("pm10.0"),
            # Environmental
            temperature_c=temperature_c,
            humidity=api_data.get("humidity"),
            pressure=api_data.get("pressure"),
            # Particle counts (# particles / 100mL)
            pm0_3_um_count=api_data.get("0.3_um_count"),
            pm0_5_um_count=api_data.get("0.5_um_count"),
            pm1_0_um_count=api_data.get("1.0_um_count"),
            pm2_5_um_count=api_data.get("2.5_um_count"),
            pm5_0_um_count=api_data.get("5.0_um_count"),
            pm10_0_um_count=api_data.get("10.0_um_count"),
            # AQI (pre-calculated for fast map rendering)
            aqi_value=aqi_value,
            aqi_category=aqi_category,
            aqi_color=aqi_color,
        )

        return reading_data

    async def close(self):
        """Clean up HTTP client connection"""
        await self.client.aclose()
