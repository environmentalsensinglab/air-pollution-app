#!/usr/bin/env python3
"""
Test PurpleAir data polling for your group.
Run this after creating your group to verify data collection works.
"""

import asyncio
import sys
import os
import httpx
from datetime import datetime

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from app.core.config import settings

async def test_data_polling():
    """Test fetching data from your PurpleAir group."""

    print("=== Testing PurpleAir Data Polling ===")

    if not settings.purpleair_api_key or settings.purpleair_api_key == "your-purpleair-api-key-here":
        print("[ERROR] PURPLEAIR_API_KEY not set in .env file!")
        return False

    # Try to read group ID from .env (you'll add this after creating the group)
    group_id = getattr(settings, 'purpleair_group_id', None)

    headers = {
        "X-API-Key": settings.purpleair_api_key
    }

    async with httpx.AsyncClient() as client:
        try:
            if group_id and group_id != "your-group-id-here":
                print(f"[INFO] Testing with Group ID: {group_id}")

                # Test group data fetch
                response = await client.get(
                    f"https://api.purpleair.com/v1/groups/{group_id}",
                    headers=headers,
                    timeout=30
                )

                if response.status_code == 200:
                    group_data = response.json()
                    sensors = group_data.get("members", [])
                    print(f"[OK] Group has {len(sensors)} sensors")

                    # Test individual sensor data
                    if sensors:
                        # Extract sensor_index from group member object
                        first_sensor = sensors[0]
                        if isinstance(first_sensor, dict):
                            sensor_id = first_sensor.get('sensor_index')
                            member_id = first_sensor.get('id')
                            created = first_sensor.get('created')
                            print(f"[INFO] Testing data fetch for sensor {sensor_id} (member {member_id}, added {created})...")
                        else:
                            sensor_id = first_sensor  # Fallback for direct sensor ID
                            print(f"[INFO] Testing data fetch for sensor {sensor_id}...")

                        sensor_response = await client.get(
                            f"https://api.purpleair.com/v1/sensors/{sensor_id}",
                            headers=headers,
                            params={
                                "fields": "pm2.5_cf_1,pm2.5_atm,temperature,humidity,pressure"
                            },
                            timeout=30
                        )

                        if sensor_response.status_code == 200:
                            sensor_data = sensor_response.json()
                            print(f"[SUCCESS] Sensor data retrieved!")
                            print(f"  PM2.5: {sensor_data['sensor'].get('pm2.5_cf_1', 'N/A')}")
                            print(f"  Temperature: {sensor_data['sensor'].get('temperature', 'N/A')}°F")
                            print(f"  Humidity: {sensor_data['sensor'].get('humidity', 'N/A')}%")
                            return True
                        else:
                            print(f"[ERROR] Failed to get sensor data: {sensor_response.status_code}")
                else:
                    print(f"[ERROR] Failed to get group data: {response.status_code}")

            else:
                print("[INFO] No group ID set, testing direct sensor access...")
                # Test with a known public sensor
                test_sensor_id = 131075  # A public sensor for testing

                response = await client.get(
                    f"https://api.purpleair.com/v1/sensors/{test_sensor_id}",
                    headers=headers,
                    params={"fields": "name,pm2.5_cf_1"},
                    timeout=30
                )

                if response.status_code == 200:
                    print("[SUCCESS] API key works! Can fetch sensor data.")
                    data = response.json()
                    print(f"  Test sensor: {data['sensor'].get('name', 'Unknown')}")
                    return True
                else:
                    print(f"[ERROR] API test failed: {response.status_code}")
                    print(f"Response: {response.text}")

        except Exception as e:
            print(f"[ERROR] Exception: {e}")

    return False

if __name__ == "__main__":
    print("🌡️ PurpleAir Polling Test")
    success = asyncio.run(test_data_polling())

    if success:
        print("\n✅ Data polling test PASSED!")
        print("Your API setup is working correctly.")
    else:
        print("\n❌ Data polling test FAILED!")
        print("Check your API key and network connection.")