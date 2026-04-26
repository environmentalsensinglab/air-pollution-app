"""
Initialize Backend with Sensors - Fix Locations from PurpleAir

Fetches real sensor locations from PurpleAir API and updates database.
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
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession
from sqlalchemy.orm import sessionmaker
from sqlalchemy import update

# Import ALL models
from app.models.sensor import Sensor
from app.models.reading import Reading
from app.models.user import User
from app.models.api_key import APIKeyVersion
from app.models.monitored_sensor import MonitoredSensor
from app.models.alert import SensorAlert, EmailNotificationLog

# ===========================
# CONFIGURATION
# ===========================

READ_API_KEY = "F81CDAF3-25F8-11F1-B596-4201AC1DC123"
BASE_URL = "https://api.purpleair.com/v1"
RATE_LIMIT = 0.1  # 100ms between requests

# Sensor IDs to update
SENSOR_IDS = [307440, 129311, 307420, 126887, 307436, 307450, 307432, 307430,
              307422, 307448, 307434, 307444, 307414, 307442, 307446, 307418]


def get_sensor_details(sensor_index):
    """Fetch sensor details from PurpleAir including location."""
    url = f"{BASE_URL}/sensors/{sensor_index}"
    headers = {"X-API-Key": READ_API_KEY}

    # Specify which fields we want
    params = {
        "sensor_index": sensor_index,
        "fields": "name,latitude,longitude,model,location_type"
    }

    try:
        response = requests.get(url, headers=headers, params=params, timeout=10)
        if response.status_code == 200:
            data = response.json()

            # PurpleAir returns sensor data in 'sensor' key
            sensor_data = data.get("sensor", data)

            return {
                "provider_sensor_id": sensor_index,
                "name": sensor_data.get("name", f"Sensor {sensor_index}"),
                "latitude": float(sensor_data.get("latitude", 0)),
                "longitude": float(sensor_data.get("longitude", 0)),
            }, None
        else:
            return None, f"HTTP {response.status_code}: {response.text[:100]}"
    except Exception as e:
        return None, str(e)


async def update_sensor_locations():
    """Update all sensors with real locations from PurpleAir."""
    print("=" * 80)
    print("Fix Sensor Locations from PurpleAir API")
    print("=" * 80)
    print()

    # Create async engine
    engine = create_async_engine(settings.database_url, echo=False)
    async_session = sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)

    print(f"✅ Connecting to database...")
    print()

    updated = 0
    failed = []

    for idx, sensor_id in enumerate(SENSOR_IDS, 1):
        print(f"[{idx:2d}/{len(SENSOR_IDS)}] Fetching sensor {sensor_id}...", end=" ")

        # Fetch from PurpleAir
        sensor_info, error = get_sensor_details(sensor_id)

        if error:
            print(f"❌ {error}")
            failed.append((sensor_id, error))
            time.sleep(RATE_LIMIT)
            continue

        # Verify we got real coordinates
        if sensor_info["latitude"] == 0 and sensor_info["longitude"] == 0:
            print(f"⚠️  No location data")
            failed.append((sensor_id, "No location"))
            time.sleep(RATE_LIMIT)
            continue

        # Update in database
        try:
            async with async_session() as session:
                stmt = (
                    update(Sensor)
                    .where(Sensor.provider_sensor_id == sensor_id)
                    .values(
                        lat=sensor_info["latitude"],
                        lon=sensor_info["longitude"],
                        name=sensor_info["name"]
                    )
                )
                result = await session.execute(stmt)
                await session.commit()

                if result.rowcount > 0:
                    print(f"✅ Updated - {sensor_info['name']}")
                    print(f"   Location: {sensor_info['latitude']:.4f}, {sensor_info['longitude']:.4f}")
                    updated += 1
                else:
                    print(f"⚠️  Not found in DB")
                    failed.append((sensor_id, "Not in database"))

        except Exception as e:
            print(f"❌ DB Error: {e}")
            failed.append((sensor_id, str(e)))

        time.sleep(RATE_LIMIT)

    print()
    print("=" * 80)
    print("RESULTS")
    print("=" * 80)
    print()
    print(f"📊 Updated: {updated}/{len(SENSOR_IDS)}")
    print(f"❌ Failed: {len(failed)}")

    if failed:
        print()
        print("Failed sensors:")
        for sensor_id, error in failed:
            print(f"   {sensor_id}: {error}")

    # Verify
    print()
    print("=" * 80)
    print("VERIFY")
    print("=" * 80)
    print()

    try:
        async with async_session() as session:
            from sqlalchemy import select

            result = await session.execute(select(Sensor))
            sensors = result.scalars().all()

            print(f"Total sensors in database: {len(sensors)}")
            print()

            # Check for 0,0 coordinates
            zero_coords = [s for s in sensors if s.lat == 0 and s.lon == 0]
            if zero_coords:
                print(f"⚠️  Still have {len(zero_coords)} sensors with 0,0 coordinates:")
                for s in zero_coords[:5]:
                    print(f"   - {s.provider_sensor_id}: {s.name}")
            else:
                print(f"✅ All sensors have real coordinates!")

            print()
            print("Sample sensors:")
            for sensor in sensors[:3]:
                print(f"  {sensor.provider_sensor_id}: {sensor.name}")
                print(f"     ({sensor.lat:.4f}, {sensor.lon:.4f})")

    except Exception as e:
        print(f"Error verifying: {e}")

    await engine.dispose()

    print()
    print("=" * 80)
    print("DONE")
    print("=" * 80)


if __name__ == "__main__":
    import asyncio
    asyncio.run(update_sensor_locations())
