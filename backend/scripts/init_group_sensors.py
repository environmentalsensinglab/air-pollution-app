"""
Initialize Backend with Sensors from PurpleAir Group

This script:
1. Gets all members from your PurpleAir group
2. Fetches sensor details (location, name, etc.) from PurpleAir API
3. Creates/updates sensors in the backend database
4. Ready for polling to start collecting readings

Usage:
    python init_group_sensors.py
"""

import os
import sys
import requests
import time
from pathlib import Path
from datetime import datetime

# Add backend to path
sys.path.insert(0, str(Path(__file__).parent.parent))

from app.core.config import settings
from app.repositories.sensor import SensorRepository
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession
from sqlalchemy.orm import sessionmaker

# Import ALL models to register them with SQLAlchemy
# This must happen BEFORE creating the engine
from app.models.sensor import Sensor
from app.models.reading import Reading
from app.models.user import User
from app.models.api_key import APIKeyVersion
from app.models.monitored_sensor import MonitoredSensor
from app.models.alert import SensorAlert, EmailNotificationLog

# ===========================
# CONFIGURATION
# ===========================

WRITE_API_KEY = "FBAC41E2-2601-11F1-B596-4201AC1DC123"  # From PURPLEAIR_WRITE_API_KEY
READ_API_KEY = "F81CDAF3-25F8-11F1-B596-4201AC1DC123"   # From PURPLEAIR_API_KEY
GROUP_ID = 2815  # Your group ID

BASE_URL = "https://api.purpleair.com/v1"
RATE_LIMIT = 0.1  # 100ms between requests

# ===========================
# API FUNCTIONS
# ===========================

def get_group_members(group_id, read_key):
    """Get all members of a group."""
    url = f"{BASE_URL}/groups/{group_id}"
    headers = {"X-API-Key": read_key}
    params = {"group_id": group_id}

    try:
        response = requests.get(url, headers=headers, params=params, timeout=10)
        if response.status_code == 200:
            data = response.json()
            members = data.get("members", [])

            member_ids = []
            if isinstance(members, list):
                for member in members:
                    if isinstance(member, dict):
                        sensor_index = member.get("sensor_index")
                        if sensor_index:
                            member_ids.append(int(sensor_index))

            return member_ids, None
        else:
            return [], f"HTTP {response.status_code}: {response.text}"
    except Exception as e:
        return [], str(e)


def get_sensor_details(sensor_index, read_key):
    """Fetch sensor details including location and name."""
    url = f"{BASE_URL}/sensors/{sensor_index}"
    headers = {"X-API-Key": read_key}
    fields = "name,latitude,longitude"

    try:
        response = requests.get(url, headers=headers, params={"sensor_index": sensor_index, "fields": fields}, timeout=10)
        if response.status_code == 200:
            data = response.json()

            # Extract sensor info
            sensor_info = {
                "provider_sensor_id": sensor_index,
                "name": data.get("name", f"Sensor {sensor_index}"),
                "latitude": float(data.get("latitude", 0)),
                "longitude": float(data.get("longitude", 0)),
            }

            return sensor_info, None
        else:
            return None, f"HTTP {response.status_code}: {response.text}"
    except Exception as e:
        return None, str(e)


async def add_sensor_to_db(sensor_info, session):
    """Add sensor to database via repository."""
    try:
        repo = SensorRepository(session)

        # Check if sensor already exists
        existing = await repo.get_by_provider_sensor_id(sensor_info["provider_sensor_id"])

        if existing:
            # Update location if changed
            if (existing.lat != sensor_info["latitude"] or
                existing.lon != sensor_info["longitude"]):
                existing.lat = sensor_info["latitude"]
                existing.lon = sensor_info["longitude"]
                existing.name = sensor_info["name"]
                await session.commit()
                return existing, "updated"
            return existing, "exists"
        else:
            # Create new sensor
            sensor = Sensor(
                provider_sensor_id=sensor_info["provider_sensor_id"],
                name=sensor_info["name"],
                lat=sensor_info["latitude"],
                lon=sensor_info["longitude"],
                provider="PurpleAir",
                is_active=True,
            )
            session.add(sensor)
            await session.commit()
            return sensor, "created"
    except Exception as e:
        return None, f"error: {str(e)}"


# ===========================
# MAIN
# ===========================

async def main():
    print("=" * 80)
    print("Initialize Backend Sensors from PurpleAir Group")
    print("=" * 80)
    print()

    # Validate credentials
    if not WRITE_API_KEY or not READ_API_KEY:
        print("❌ ERROR: API keys not configured")
        return

    print(f"✅ Configuration:")
    print(f"   Group ID: {GROUP_ID}")
    print(f"   API Base: {BASE_URL}")
    print()

    # ===========================
    # STEP 1: Get group members
    # ===========================
    print("=" * 80)
    print("STEP 1: Get Group Members")
    print("=" * 80)
    print()

    member_ids, error = get_group_members(GROUP_ID, READ_API_KEY)
    if error:
        print(f"❌ Failed to get group members: {error}")
        return

    print(f"✅ Found {len(member_ids)} sensors in group")
    print(f"   Sensor IDs: {member_ids}")
    print()

    if not member_ids:
        print("⚠️  No sensors in group. Nothing to initialize.")
        return

    # ===========================
    # STEP 2: Setup database
    # ===========================
    print("=" * 80)
    print("STEP 2: Connect to Database")
    print("=" * 80)
    print()

    try:
        # Create async engine
        engine = create_async_engine(
            settings.database_url,
            echo=False,
        )

        async_session = sessionmaker(
            engine,
            class_=AsyncSession,
            expire_on_commit=False
        )

        print(f"✅ Database URL: {settings.database_url[:50]}...")
        print()

    except Exception as e:
        print(f"❌ Failed to connect to database: {e}")
        print("   Make sure PostgreSQL is running: docker-compose up")
        return

    # ===========================
    # STEP 3: Fetch and store sensor details
    # ===========================
    print("=" * 80)
    print("STEP 3: Fetch Sensor Details from PurpleAir")
    print("=" * 80)
    print()

    created = 0
    updated = 0
    failed = []

    for idx, sensor_id in enumerate(member_ids, 1):
        print(f"[{idx:2d}/{len(member_ids)}] Fetching sensor {sensor_id}...", end=" ")

        # Fetch sensor details
        sensor_info, error = get_sensor_details(sensor_id, READ_API_KEY)

        if error:
            print(f"❌ {error}")
            failed.append((sensor_id, error))
            time.sleep(RATE_LIMIT)
            continue

        # Add to database
        async with async_session() as session:
            db_sensor, status = await add_sensor_to_db(sensor_info, session)

            if status == "created":
                print(f"✅ Created - {sensor_info['name']}")
                created += 1
            elif status == "updated":
                print(f"🔄 Updated - {sensor_info['name']}")
                updated += 1
            elif status == "exists":
                print(f"⏭️  Exists - {sensor_info['name']}")
            else:
                print(f"❌ {status}")
                failed.append((sensor_id, status))

        time.sleep(RATE_LIMIT)

    print()
    print(f"📊 Results:")
    print(f"   Created: {created}")
    print(f"   Updated: {updated}")
    print(f"   Failed: {len(failed)}")

    if failed:
        print(f"\n❌ Failed sensors:")
        for sensor_id, error in failed:
            print(f"   - {sensor_id}: {error}")

    print()

    # ===========================
    # STEP 4: Verify
    # ===========================
    print("=" * 80)
    print("STEP 4: Verify Sensors in Database")
    print("=" * 80)
    print()

    try:
        async with async_session() as session:
            from sqlalchemy import select

            result = await session.execute(select(Sensor))
            sensors = result.scalars().all()

            print(f"✅ Total sensors in database: {len(sensors)}")
            print()
            print("Sensors with locations:")
            for sensor in sensors:
                print(f"  • {sensor.name}")
                print(f"    ID: {sensor.provider_sensor_id}")
                print(f"    Location: {sensor.lat:.4f}, {sensor.lon:.4f}")
                print()
    except Exception as e:
        print(f"⚠️  Could not verify: {e}")

    # Close engine
    await engine.dispose()

    # ===========================
    # Summary
    # ===========================
    print("=" * 80)
    print("INITIALIZATION COMPLETE")
    print("=" * 80)
    print()
    print("✅ Your sensors are now initialized with locations!")
    print()
    print("Next steps:")
    print("  1. Ensure backend API is running (uvicorn)")
    print("  2. Start Celery worker for polling")
    print("  3. Start Flutter app to see sensors on map")
    print("  4. Polling will start in 5 minutes and fetch readings")
    print()


if __name__ == "__main__":
    import asyncio
    asyncio.run(main())
