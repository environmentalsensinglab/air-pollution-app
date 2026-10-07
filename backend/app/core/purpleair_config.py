"""
PurpleAir Real-Time Monitoring Configuration

🎯 CENTRAL SOURCE OF TRUTH FOR ALL PURPLE AIR INTEGRATION

This file contains EVERY parameter that controls the real-time polling system.
Developers and researchers can modify this file without touching any other code.

Key Design Principles:
- Single file, all parameters in one place
- Uses PurpleAir's bounding-box sensor query (one request = every sensor in
  an area — no manual group/sensor management needed)
- All parameters with clear comments explaining what and why
- Sensible defaults that work for most use cases
- SECRETS (API keys) loaded from .env file for security

ARCHITECTURE CHOICE: Bounding-box query (GET /v1/sensors?nwlat=...&nwlng=...&selat=...&selng=...)
WHY: One API call fetches every outdoor sensor inside a lat/lon rectangle,
     automatically — no need to manually add each sensor to a PurpleAir
     group first. New community sensors that pop up inside the box are
     picked up on the next poll with zero admin work.
PREVIOUSLY: Used the PurpleAir Groups API (a manually-curated group of
     sensor IDs). Replaced because it required hand-adding every sensor and
     silently missed new ones — confirmed live on 2026-09-16 that the
     bounding box below returns 2 extra Modiin sensors the group never had.

HOW TO USE:
1. Set PURPLEAIR_BBOX_NWLAT / NWLNG / SELAT / SELNG in .env (or use the
   defaults below) to the rectangle you want monitored.
2. Set PURPLEAIR_API_KEY in .env.
3. Restart Celery worker/beat - data flows automatically!

TRANSPARENCY NOTE: This is the only file you need to change for most use cases.
                   All other files read from here.
"""

import os
from datetime import timedelta
from pathlib import Path

# Load .env file if python-dotenv is available
try:
    from dotenv import load_dotenv
    env_path = Path(__file__).resolve().parents[2] / ".env"
    load_dotenv(env_path)
except ImportError:
    pass  # dotenv not installed, rely on system env vars

# ============================================================================
# 1. PURPLEAIR API AUTHENTICATION (FROM .ENV - DO NOT HARDCODE!)
# ============================================================================

# WHY FROM .ENV: API keys are secrets - never commit to git
# HOW: Add to backend/.env: PURPLEAIR_API_KEY=your-key-here
# GET KEY: https://develop.purpleair.com/ (free 1M points/month)
PURPLEAIR_API_KEY = os.getenv("PURPLEAIR_API_KEY", "")

# Base URL for all API calls (change if PurpleAir moves endpoint)
PURPLEAIR_API_BASE_URL = "https://api.purpleair.com/v1"

# ============================================================================
# 2. PURPLEAIR BOUNDING-BOX CONFIGURATION (Which Area to Monitor)
# ============================================================================

# WHY BOUNDING BOX: PurpleAir's /v1/sensors endpoint accepts a lat/lon
# rectangle and returns every sensor inside it in ONE request — no manual
# "add this sensor to my group" step required. This is what defines "the
# city" for now (single-area only; per-city bounding boxes are a planned
# multi-city extension, not implemented yet).
#
# ALTERNATIVE: Groups API (manual curation) — replaced, see module docstring.
# ALTERNATIVE: /v1/sensors/{id} per sensor (100ms each) — no auto-discovery.

# Default: Modiin, Israel (from 4 user-supplied corner points, taken as the
# enclosing rectangle). Override any of these in .env to monitor a different
# area — no code change needed.
PURPLEAIR_BBOX_NWLAT = float(os.getenv("PURPLEAIR_BBOX_NWLAT", "31.934687"))
PURPLEAIR_BBOX_NWLNG = float(os.getenv("PURPLEAIR_BBOX_NWLNG", "34.970291"))
PURPLEAIR_BBOX_SELAT = float(os.getenv("PURPLEAIR_BBOX_SELAT", "31.866191"))
PURPLEAIR_BBOX_SELNG = float(os.getenv("PURPLEAIR_BBOX_SELNG", "35.056475"))

# Read keys for PRIVATE sensors (only if you have private sensors)
# WHY: Private sensors require their specific read_key for API access
# HOW: Each sensor has its own read_key (16 chars, from PurpleAir registration)
# WHAT: Only include sensors that are marked private (private=1)
# EXAMPLE: {"72171": "abc123def456789", "12066": "xyz789uvw012345"}
SENSOR_READ_KEYS = {}  # Empty dict if all sensors are public

# ============================================================================
# 3. POLLING BEHAVIOR (HOW OFTEN WE FETCH DATA)
# ============================================================================

# WHY CONFIGURABLE: Different use cases need different frequencies
#   - Every 1 min: Research needing high-frequency data (expensive)
#   - Every 5 min: Balanced real-time + API cost (RECOMMENDED)
#   - Every 15 min: Low-cost mode for simple monitoring
#   - Every 1 hr: Archive/backup mode (minimal API usage)

# HOW: Celery Beat scheduler runs poll_all_monitored_sensors() at this interval
# WHAT: Timedelta object (Python standard library)
POLLING_INTERVAL = timedelta(minutes=5)

# WHY: PurpleAir has rate limits (100ms minimum between requests)
#      This prevents overwhelming their servers
# HOW: Threading adds this delay between each sensor API call
# WHAT: Milliseconds to wait between consecutive API requests
RATE_LIMIT_DELAY_MS = 100

# WHY: Safety mechanism - if a sensor request hangs, timeout prevents pile-up
# HOW: httpx client uses this in every API request
# WHAT: Seconds to wait before giving up on a request
API_REQUEST_TIMEOUT_SECONDS = 30

# ============================================================================
# 4. DATA RETENTION POLICY (HOW MUCH DATA TO KEEP)
# ============================================================================

# WHY 1 YEAR:
#   - Researchers need seasonal/monthly CSV/JSON exports
#   - ~18 sensors × 288 readings/day ≈ 1.9M rows/year — small for Postgres
#     (the (sensor_id, timestamp) index keeps range queries fast)
#
# HISTORICAL QUERIES ENABLED:
#   - "What's the average PM2.5 at 8am on weekdays?"
#   - "Compare this month to the same month last season"
#   - "Export every reading for March"

# HOW: After polling completes, automatic cleanup deletes readings older than this
# WHAT: Number of days; readings with timestamp > (now - N days) are kept.
#       Overridable via DATA_RETENTION_DAYS in .env.
DATA_RETENTION_DAYS = int(os.getenv("DATA_RETENTION_DAYS", "365"))

# WHY: Automatic cleanup is efficient but you might want different windows
#      for different sensor types (e.g., keep research data longer)
# HOW: If False, old readings never auto-delete (must handle manually)
# WHAT: Boolean - True = auto-cleanup enabled, False = manual cleanup only
AUTO_CLEANUP_ENABLED = True

# ============================================================================
# 5. WHICH SENSORS TO MONITOR (AUTOMATIC — EVERYTHING IN THE BOUNDING BOX)
# ============================================================================

# Every outdoor sensor inside PURPLEAIR_BBOX_* (section 2, above) is
# monitored automatically — nothing to add or maintain manually. To change
# which sensors are monitored, change the bounding box.
#
# The old per-sensor admin endpoints (POST /api/v1/admin/monitor-sensor) and
# MonitoredSensor table still exist but are no longer used by the poller —
# they predate the bounding-box approach.

# ============================================================================
# 6. FIELD SELECTION (WHAT DATA TO PULL FROM THE API)
# ============================================================================

# WHY SEPARATE: Each field from PurpleAir API consumes points (costs $$)
#               Only request fields you actually need
#               
# HOW: Sent as ?fields=pm2.5,pm10.0,temperature,... in API query string
#      PurpleAir returns only these fields (saves bandwidth)

# WHAT: Comma-separated string of field names
# REFERENCE: https://api.purpleair.com/#api-sensors-get-sensor-data

SELECTED_FIELDS = ",".join([
    # === Identification (always needed) ===
    "name",              # Sensor name from PurpleAir
    "sensor_index",      # Unique sensor ID
    "location_type",     # "indoor" or "outside"

    # === Location (useful for mapping) ===
    "latitude",          # Decimal degrees (-90 to 90)
    "longitude",         # Decimal degrees (-180 to 180)
    "altitude",          # Meters above sea level

    # === AIR QUALITY - Mass Concentration (μg/m³) - DUAL CHANNEL SUPPORT ===
    # Channel A (individual data)
    "pm1.0_atm_a",       # PM1.0 from Channel A
    "pm2.5_atm_a",       # PM2.5 from Channel A (most commonly monitored)
    "pm10.0_atm_a",      # PM10.0 from Channel A

    # Channel B (individual data)
    "pm1.0_atm_b",       # PM1.0 from Channel B
    "pm2.5_atm_b",       # PM2.5 from Channel B
    "pm10.0_atm_b",      # PM10.0 from Channel B

    # Averaged/Combined data (PurpleAir's calculation, for validation)
    "pm1.0_atm",         # Average PM1.0 (A+B, excluding downgraded channels)
    "pm2.5_atm",         # Average PM2.5 (A+B, excluding downgraded channels)
    "pm10.0_atm",        # Average PM10.0 (A+B, excluding downgraded channels)

    # === AIR QUALITY - CF=1 channel (µg/m³) - REQUIRED for US EPA correction ===
    # PurpleAir's default "US EPA" map conversion applies the Barkjohn et al.
    # (2021) humidity correction to CF=1 PM2.5 (NOT the "atm" variant above)
    # before computing AQI. apply_epa_correction() in services/aqi.py requires
    # this field — without it, our AQI cannot match map.purpleair.com.
    "pm1.0_cf_1_a", "pm2.5_cf_1_a", "pm10.0_cf_1_a",
    "pm1.0_cf_1_b", "pm2.5_cf_1_b", "pm10.0_cf_1_b",
    "pm1.0_cf_1", "pm2.5_cf_1", "pm10.0_cf_1",

    # NOTE on AQI input: verified live against map.purpleair.com
    # (2026-09-16) — the map's "US EPA PM2.5 (AQI) 10-minute" layer computes
    # AQI from RAW, uncorrected 10-minute-averaged atm PM2.5, NOT the
    # Barkjohn/CF=1-corrected value the "US EPA" name might suggest. The
    # Groups /members endpoint has no pre-averaged field, so we compute the
    # 10-minute window average ourselves from recent stored readings (see
    # purpleair_poller._finalize_window_aqi). cf_1 is still fetched and
    # correction still computed, but only stored as diagnostic data
    # (pm2_5_corrected) — it does not drive aqi_value or the main PM2.5.

    # === ENVIRONMENTAL SENSORS - DUAL CHANNEL ===
    # Channel A environmental data
    "temperature_a",     # Temperature in °F from Channel A (convert if needed)
    "humidity_a",        # Relative humidity (0-100%) from Channel A
    "pressure_a",        # Atmospheric pressure in millibars from Channel A

    # Channel B environmental data
    "temperature_b",     # Temperature in °F from Channel B (convert if needed)
    "humidity_b",        # Relative humidity (0-100%) from Channel B
    "pressure_b",        # Atmospheric pressure in millibars from Channel B

    # Averaged environmental data (for fallback/validation)
    "temperature",       # Average temperature in °F (convert if needed)
    "humidity",          # Average relative humidity (0-100%)
    "pressure",          # Average atmospheric pressure in millibars

    # === PARTICLE COUNTS - DUAL CHANNEL (per deciliter) ===
    # Channel A particle counts
    "0.3_um_count_a",    # Particles > 0.3 μm from Channel A
    "0.5_um_count_a",    # Particles > 0.5 μm from Channel A
    "1.0_um_count_a",    # Particles > 1.0 μm from Channel A
    "2.5_um_count_a",    # Particles > 2.5 μm from Channel A
    "5.0_um_count_a",    # Particles > 5.0 μm from Channel A
    "10.0_um_count_a",   # Particles > 10.0 μm from Channel A

    # Channel B particle counts
    "0.3_um_count_b",    # Particles > 0.3 μm from Channel B
    "0.5_um_count_b",    # Particles > 0.5 μm from Channel B
    "1.0_um_count_b",    # Particles > 1.0 μm from Channel B
    "2.5_um_count_b",    # Particles > 2.5 μm from Channel B
    "5.0_um_count_b",    # Particles > 5.0 μm from Channel B
    "10.0_um_count_b",   # Particles > 10.0 μm from Channel B

    # Averaged particle counts (for fallback/validation)
    "0.3_um_count",      # Particles > 0.3 μm (average)
    "0.5_um_count",      # Particles > 0.5 μm (average)
    "1.0_um_count",      # Particles > 1.0 μm (average)
    "2.5_um_count",      # Particles > 2.5 μm (average)
    "5.0_um_count",      # Particles > 5.0 μm (average)
    "10.0_um_count",     # Particles > 10.0 μm (average)

    # === DEVICE HEALTH (Channel-specific data not commonly available) ===
    "rssi",              # WiFi signal strength (dBm, -100 to 0)
    "uptime",            # Minutes since last reboot
    "last_seen",         # Unix timestamp of last reported data
    "confidence",        # Data quality confidence (0-100%)
])

# ============================================================================
# 7. AQI (AIR QUALITY INDEX) CALCULATION
# ============================================================================

# WHY: AQI converts raw PM2.5 values (μg/m³) to a 0-500 scale that's easier
#      for users to understand. Different regions use different standards.
#
# WHAT THIS CONTROLS: Which AQI calculation algorithm to use for all readings.
#                     The calculated AQI is stored in the database alongside
#                     raw PM2.5 values for fast map rendering.
#
# AVAILABLE OPTIONS:
#   - "US_EPA"  : United States EPA standard (DEFAULT)
#                 Most widely used internationally, especially with PurpleAir
#                 Breakpoints: 0-12=Good, 12.1-35.4=Moderate, etc.
#
#   - "EU"      : European Air Quality Index
#                 Different (stricter) breakpoints for PM2.5
#                 Normalized to 0-500 scale for consistency
#
# CHANGING ALGORITHM:
#   1. Update this value
#   2. Restart Celery worker
#   3. New readings will use new algorithm
#   4. Historical readings keep their original AQI (no recalculation)
#
# TO RECALCULATE HISTORICAL DATA:
#   Run: python -m app.scripts.recalculate_aqi (TODO: implement if needed)

AQI_ALGORITHM = os.getenv("AQI_ALGORITHM", "US_EPA")  # "US_EPA" or "EU"

# Helper to convert string to enum (used by aqi.py)
def get_aqi_algorithm():
    """
    Get the configured AQI algorithm as an enum.
    
    Returns:
        AQIAlgorithm enum value
    """
    from app.services.aqi import AQIAlgorithm
    if AQI_ALGORITHM.upper() == "EU":
        return AQIAlgorithm.EU
    return AQIAlgorithm.US_EPA


# ============================================================================
# 8. ERROR HANDLING & LOGGING
# ============================================================================

# WHY: During polling, some requests might fail (network issues, sensor offline)
#      Track errors for debugging and monitoring

# HOW: If True, every failed sensor is logged with error message
# WHAT: Boolean - enables detailed error logging
LOG_POLLING_ERRORS = True

# HOW: If True, successful polls also logged (can be noisy)
# WHAT: Boolean - True = verbose logging, False = silent unless errors
LOG_POLLING_SUCCESS = False

# ============================================================================
# 8. ADVANCED: CELERY BEAT CONFIGURATION
# ============================================================================

# WHY: Celery Beat is the scheduler that triggers polls
#      This config tells it what to run and when

# HOW: Celery reads this schedule and triggers tasks
# WHAT: Used internally by Celery worker

# This is filled in by the Celery task registration
# (see app/workers/celery_app.py for implementation)
# You don't need to edit this unless you have multiple polling tasks

# ============================================================================
# 9. QUICK START
# ============================================================================

"""
SETUP GUIDE FOR BOUNDING-BOX POLLING:

STEP 1: Get an API Key
   a. Visit: https://develop.purpleair.com/
   b. Sign in with Google (free)
   c. Create a READ key
   d. Paste it below: PURPLEAIR_API_KEY

STEP 2: Pick Your Area
   - Find the lat/lon corners of the rectangle you want monitored
     (e.g. drag a box on https://map.purpleair.com/ and read the corner
     coordinates, or use any map tool)
   - Set PURPLEAIR_BBOX_NWLAT / NWLNG / SELAT / SELNG in .env — no need to
     add individual sensors anywhere; every outdoor sensor inside the box is
     picked up automatically, including new ones that appear later.

STEP 3: Start Services (3 terminals)
   Terminal 1: Backend API
     cd backend && uvicorn app.main:app --reload

   Terminal 2: Celery Worker
     cd backend && celery -A app.workers.celery_app worker --loglevel=info

   Terminal 3: Celery Beat
     cd backend && celery -A app.workers.celery_app beat --loglevel=info

STEP 4: Verify
   - Check Celery logs: "Received task poll_purpleair" every 5 minutes,
     followed by "Fetched N sensors in bounds" / "Inserted N readings"
   - Data should appear in database within the first 5 minutes

TROUBLESHOOTING:

Problem: "No data appearing" / "Fetched 0 sensors in bounds"
  → Check PURPLEAIR_BBOX_* values form a real rectangle (nwlat > selat)
  → Check the box actually contains outdoor PurpleAir sensors — look it up
    on https://map.purpleair.com/ first
  → Check PURPLEAIR_API_KEY is valid (not "your-api-key-here")

Problem: "401 Unauthorized"
  → Invalid API key

Problem: "Rate limit exceeded"
  → Shouldn't happen — this is one request per poll cycle
  → Check Celery isn't triggering too frequently; verify POLLING_INTERVAL
"""

# ============================================================================
# 9. INTERNAL: Don't edit below unless you know what you're doing
# ============================================================================

# Derived values (calculated from above)

# Convert polling interval to seconds for database records
POLLING_INTERVAL_SECONDS = POLLING_INTERVAL.total_seconds()

# Convert rate limit to seconds
RATE_LIMIT_DELAY_SECONDS = RATE_LIMIT_DELAY_MS / 1000.0

# Validate API key is set (warning only, doesn't block startup)
if not PURPLEAIR_API_KEY:
    import warnings
    warnings.warn(
        "⚠️  PURPLEAIR_API_KEY is not set! "
        "Add PURPLEAIR_API_KEY=your-key to backend/.env file",
        RuntimeWarning,
    )

# Validate the bounding box forms a real rectangle (NW must be north/west of SE)
if PURPLEAIR_BBOX_NWLAT <= PURPLEAIR_BBOX_SELAT or PURPLEAIR_BBOX_NWLNG >= PURPLEAIR_BBOX_SELNG:
    import warnings
    warnings.warn(
        "⚠️  PURPLEAIR_BBOX_* does not form a valid rectangle "
        "(expected nwlat > selat and nwlng < selng)! "
        "Check PURPLEAIR_BBOX_NWLAT/NWLNG/SELAT/SELNG in backend/.env",
        RuntimeWarning,
    )
