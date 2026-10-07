#!/usr/bin/env python3
"""
Alternative approach: Monitor individual sensors without creating a group.
Use this if you only have read-only API access.
"""

import asyncio
import sys
import os
import httpx

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from app.core.config import settings

# Your sensor IDs (same as before)
YOUR_SENSOR_IDS = [
    307418,
    307422,
    307448,
    307434,
    307444
]

async def test_read_only_access():
    """Test if we can read your sensors with current API key."""

    print("=== Testing Read-Only API Access ===")
    print(f"Testing {len(YOUR_SENSOR_IDS)} sensors...")

    if settings.purpleair_api_key == "your-purpleair-api-key-here":
        print("[ERROR] Please update your PURPLEAIR_API_KEY in .env file!")
        return False

    headers = {
        "X-API-Key": settings.purpleair_api_key
    }

    successful_sensors = []
    failed_sensors = []

    async with httpx.AsyncClient() as client:
        for i, sensor_id in enumerate(YOUR_SENSOR_IDS, 1):
            print(f"[{i}/{len(YOUR_SENSOR_IDS)}] Testing sensor {sensor_id}...")

            try:
                response = await client.get(
                    f"https://api.purpleair.com/v1/sensors/{sensor_id}",
                    headers=headers,
                    params={
                        "fields": "name,pm2.5_cf_1,pm2.5_atm,temperature,humidity,pressure,last_seen"
                    },
                    timeout=30
                )

                if response.status_code == 200:
                    data = response.json()
                    sensor = data['sensor']
                    print(f"    [OK] {sensor.get('name', 'Unknown')} - PM2.5: {sensor.get('pm2.5_cf_1', 'N/A')}")
                    successful_sensors.append(sensor_id)
                else:
                    print(f"    [FAIL] Error {response.status_code}")
                    failed_sensors.append(sensor_id)

            except Exception as e:
                print(f"    [ERROR] {str(e)}")
                failed_sensors.append(sensor_id)

        # Summary
        print(f"\n=== Results ===")
        print(f"✅ Successful: {len(successful_sensors)} sensors")
        print(f"❌ Failed: {len(failed_sensors)} sensors")

        if successful_sensors:
            print(f"\nWorking sensors: {successful_sensors}")
            print("\n🎉 Good news! Your API key can read sensor data.")
            print("💡 You can monitor these sensors even without group creation.")
            return True
        else:
            print(f"\n❌ No sensors accessible. Check:")
            print("   1. API key validity")
            print("   2. Sensor IDs are correct")
            print("   3. Sensors are public or you have access")
            return False

if __name__ == "__main__":
    print("🔍 PurpleAir Read-Only Test")
    success = asyncio.run(test_read_only_access())

    if success:
        print(f"\n✅ READ ACCESS WORKS!")
        print("Options:")
        print("1. Request write API key for group management")
        print("2. Continue with individual sensor monitoring")
    else:
        print(f"\n❌ READ ACCESS FAILED!")
        print("Check your API key and sensor IDs.")