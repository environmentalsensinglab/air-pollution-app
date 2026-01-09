"""
Admin API Endpoints - Dynamic Sensor Management

🎯 WHAT THESE DO:

REST API endpoints that let developers/researchers manage which sensors to monitor
WITHOUT editing any code or restarting the app.

ENDPOINTS:
  POST   /api/v1/admin/monitor-sensor        - Add a sensor
  DELETE /api/v1/admin/monitor-sensor/{id}  - Stop monitoring a sensor
  GET    /api/v1/admin/monitored-sensors     - List all monitored sensors

🎯 WHY SEPARATE ROUTER:

admin.py is intentionally separate because:
- Security consideration: Could add auth middleware later
- Semantics: These are admin operations (different from data queries)
- Organization: Keeps routes grouped logically

🎯 TRANSPARENCY:

These endpoints are the USER-FACING interface to MonitoredSensor table.
Polling task automatically reads what's in MonitoredSensor table.
So adding sensor via API → automatically gets polled next cycle.

EXAMPLE FLOW:
1. Developer: curl -X POST http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=72171&name="Downtown"
2. Endpoint creates MonitoredSensor in DB
3. Polling task (runs in background) reads updated table
4. Next cycle (max 5 min wait) includes this sensor
5. Data flows into readings table
"""

from datetime import datetime
from typing import List

from fastapi import APIRouter, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import AsyncSessionLocal
from app.models.monitored_sensor import MonitoredSensor
from app.schemas.monitored_sensor import (
    MonitoredSensorCreate,
    MonitoredSensorRead,
)

router = APIRouter(prefix="/admin", tags=["Admin"])


@router.post("/monitor-sensor", response_model=dict)
async def add_monitored_sensor(
    sensor_index: int = Query(
        ...,
        ge=0,
        le=999999,
        description="PurpleAir sensor index (find on map.purpleair.com)",
    ),
    name: str = Query(
        None,
        min_length=1,
        max_length=255,
        description="Human-readable name for this sensor",
    ),
) -> dict:
    """
    Add a sensor to active monitoring.
    
    WHAT: Creates a new MonitoredSensor record in database
    
    HOW:
    1. Check if already monitoring this sensor_index
    2. If yes, return 409 Conflict
    3. If no, create MonitoredSensor(sensor_index, name)
    4. Next polling cycle automatically includes it
    
    WHY SEPARATE FROM SENSOR:
    - Sensor table: static metadata from PurpleAir
    - MonitoredSensor table: dynamic list of sensors WE monitor
    - One Sensor can exist without being monitored
    - Can monitor same sensor multiple ways (multiple MonitoredSensor records)
    
    CURL EXAMPLE:
    curl -X POST "http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=72171&name=Downtown%20LA"
    
    RESPONSE:
    {"status": "ok", "sensor_index": 72171}
    
    ERRORS:
    - 409: Sensor already being monitored
    - 422: sensor_index or name validation failed
    """
    # Use default name if not provided
    sensor_name = name or f"Sensor {sensor_index}"

    async with AsyncSessionLocal() as session:
        # === Check if Already Monitored ===
        stmt = select(MonitoredSensor).where(
            MonitoredSensor.sensor_index == sensor_index
        )
        result = await session.execute(stmt)
        existing = result.scalars().first()

        if existing:
            # WHY 409: Means "this resource already exists"
            # REST conventions: 409 Conflict for duplicate creation attempts
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Already monitoring sensor {sensor_index}",
            )

        # === Create New Monitored Sensor ===
        # WHY no error checking: MonitoredSensor model handles all validation
        # Pydantic will validate sensor_index range
        new_monitored = MonitoredSensor(
            sensor_index=sensor_index,
            name=sensor_name,
        )

        session.add(new_monitored)
        await session.commit()

        return {
            "status": "ok",
            "sensor_index": sensor_index,
            "message": f"Now monitoring sensor {sensor_index} ({sensor_name})",
        }


@router.delete("/monitor-sensor/{sensor_index}", response_model=dict)
async def remove_monitored_sensor(
    sensor_index: int = Query(
        ...,
        ge=0,
        le=999999,
        description="PurpleAir sensor index to stop monitoring",
    ),
) -> dict:
    """
    Stop monitoring a sensor.
    
    WHAT: Deletes MonitoredSensor record (but keeps historical readings)
    
    HOW:
    1. Find MonitoredSensor with this sensor_index
    2. If not found, return 404
    3. If found, delete it
    4. Next polling cycle automatically excludes it
    5. Historical readings STAY in database (data preservation)
    
    WHY DELETE not just is_active=False:
    - Option A: Delete (clean removal, used here)
    - Option B: Toggle is_active=False (allows re-enable)
    Choose A for simplicity; can always re-add if needed
    
    CURL EXAMPLE:
    curl -X DELETE "http://localhost:8000/api/v1/admin/monitor-sensor/72171"
    
    RESPONSE:
    {"status": "ok", "sensor_index": 72171}
    
    ERRORS:
    - 404: Sensor not being monitored
    """
    async with AsyncSessionLocal() as session:
        # === Find Sensor ===
        stmt = select(MonitoredSensor).where(
            MonitoredSensor.sensor_index == sensor_index
        )
        result = await session.execute(stmt)
        sensor = result.scalars().first()

        if not sensor:
            # WHY 404: Means "this resource doesn't exist"
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Not monitoring sensor {sensor_index}",
            )

        # === Delete It ===
        await session.delete(sensor)
        await session.commit()

        return {
            "status": "ok",
            "sensor_index": sensor_index,
            "message": f"Stopped monitoring sensor {sensor_index}",
        }


@router.get("/monitored-sensors", response_model=dict)
async def list_monitored_sensors() -> dict:
    """
    List all sensors currently being monitored.
    
    WHAT: Returns all MonitoredSensor records with status
    
    HOW:
    1. Query all MonitoredSensor records
    2. Format each with status info
    3. Return list with metadata
    
    WHY USEFUL:
    - Transparency: See what polling is doing
    - Debugging: Check last_polled_at and last_error
    - Monitoring: Track which sensors are active
    
    CURL EXAMPLE:
    curl "http://localhost:8000/api/v1/admin/monitored-sensors"
    
    RESPONSE:
    {
        "total": 2,
        "sensors": [
            {
                "sensor_index": 72171,
                "name": "Downtown LA",
                "is_active": true,
                "created_at": "2026-01-09T10:00:00+00:00",
                "last_polled_at": "2026-01-09T14:35:00+00:00",
                "last_error": null,
                "last_error_at": null
            },
            ...
        ]
    }
    """
    async with AsyncSessionLocal() as session:
        # === Query All Monitored Sensors ===
        stmt = select(MonitoredSensor)
        result = await session.execute(stmt)
        sensors = result.scalars().all()

        # === Format Response ===
        sensor_list = [
            {
                "sensor_index": s.sensor_index,
                "name": s.name,
                "is_active": s.is_active,
                "created_at": s.created_at,
                "last_polled_at": s.last_polled_at,
                "last_error": s.last_error,
                "last_error_at": s.last_error_at,
                # Derived info (useful for monitoring)
                "status": (
                    "✓ Polling"
                    if s.is_active and s.last_polled_at
                    else "⏸ Paused"
                    if not s.is_active
                    else "⚠ Waiting for first poll"
                ),
                "minutes_since_poll": (
                    round(
                        (datetime.utcnow() - s.last_polled_at).total_seconds()
                        / 60
                    )
                    if s.last_polled_at
                    else None
                ),
            }
            for s in sensors
        ]

        return {
            "total": len(sensor_list),
            "timestamp": datetime.utcnow().isoformat(),
            "sensors": sensor_list,
        }
