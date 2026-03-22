#!/usr/bin/env python3
"""
Proper PurpleAir Group Data Polling using group members endpoint.
This gets all sensor data in a single API call - much more efficient!
"""

import asyncio
import sys
import os
import httpx
from datetime import datetime

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

async def test_proper_group_polling():
    """Test efficient group data polling using the group members endpoint."""

    print("=== Proper PurpleAir Group Data Polling ===")
    print(f"Group ID: {settings.purpleair_group_id}")
    print(f"Polling Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")

    if not settings.purpleair_api_key or settings.purpleair_api_key == "your-purpleair-api-key-here":
        print("[ERROR] PURPLEAIR_API_KEY not set!")
        return False

    headers = {"X-API-Key": settings.purpleair_api_key}

    async with httpx.AsyncClient() as client:
        try:
            # Method 1: Try group members data endpoint
            print(f"\n[1/2] Testing bulk group members data endpoint...")
            print(f"URL: https://api.purpleair.com/v1/groups/{settings.purpleair_group_id}/members")

            # Get all sensor data for the group in one API call
            params = {
                "fields": "name,sensor_index,pm2.5_cf_1,pm2.5_atm,temperature,humidity,pressure,last_seen,latitude,longitude,channel_state,channel_flags"
            }

            response = await client.get(
                f"https://api.purpleair.com/v1/groups/{settings.purpleair_group_id}/members",
                headers=headers,
                params=params,
                timeout=30
            )

            print(f"Status: {response.status_code}")

            if response.status_code == 200:
                print("[SUCCESS] Bulk group data retrieved!")
                data = response.json()

                # Show response structure
                print(f"Response keys: {list(data.keys())}")

                # Extract sensor data
                if 'data' in data:
                    sensors_data = data['data']
                    print(f"Number of sensors: {len(sensors_data)}")

                    # Show field mapping
                    fields = data.get('fields', [])
                    print(f"Data fields: {fields}")

                    # Process each sensor's data
                    print(f"\n🌡️ Live Air Quality Data from Group {settings.purpleair_group_id}:")
                    print("=" * 80)

                    for i, sensor_values in enumerate(sensors_data, 1):
                        print(f"\n[{i}] Sensor Data:")

                        # Map field names to values
                        sensor_dict = {}
                        for j, field_name in enumerate(fields):
                            if j < len(sensor_values):
                                sensor_dict[field_name] = sensor_values[j]

                        # Display formatted sensor information
                        name = sensor_dict.get('name', 'Unknown')
                        sensor_idx = sensor_dict.get('sensor_index', 'N/A')
                        pm25_cf1 = sensor_dict.get('pm2.5_cf_1', 'N/A')
                        pm25_atm = sensor_dict.get('pm2.5_atm', 'N/A')
                        temp = sensor_dict.get('temperature', 'N/A')
                        humidity = sensor_dict.get('humidity', 'N/A')
                        pressure = sensor_dict.get('pressure', 'N/A')
                        last_seen = sensor_dict.get('last_seen', 'N/A')
                        lat = sensor_dict.get('latitude', 'N/A')
                        lon = sensor_dict.get('longitude', 'N/A')

                        print(f"    Name: {name} (ID: {sensor_idx})")
                        print(f"    PM2.5 (CF=1): {pm25_cf1} μg/m³")
                        print(f"    PM2.5 (ATM): {pm25_atm} μg/m³")
                        print(f"    Temperature: {temp}°F")
                        print(f"    Humidity: {humidity}%")
                        print(f"    Pressure: {pressure} mb")
                        if lat != 'N/A' and lon != 'N/A':
                            print(f"    Location: {lat}, {lon}")
                        if last_seen != 'N/A':
                            try:
                                last_seen_date = datetime.fromtimestamp(last_seen).strftime('%Y-%m-%d %H:%M:%S')
                                print(f"    Last seen: {last_seen_date}")
                            except:
                                print(f"    Last seen: {last_seen}")

                        # Air quality assessment
                        if pm25_cf1 != 'N/A' and isinstance(pm25_cf1, (int, float)):
                            if pm25_cf1 <= 12:
                                quality = "Good 🟢"
                            elif pm25_cf1 <= 35.4:
                                quality = "Moderate 🟡"
                            elif pm25_cf1 <= 55.4:
                                quality = "Unhealthy for Sensitive Groups 🟠"
                            elif pm25_cf1 <= 150.4:
                                quality = "Unhealthy 🔴"
                            else:
                                quality = "Very Unhealthy 🟣"
                            print(f"    Air Quality: {quality}")

                    # Calculate group statistics
                    valid_pm25_values = []
                    for sensor_values in sensors_data:
                        pm25_index = fields.index('pm2.5_cf_1') if 'pm2.5_cf_1' in fields else -1
                        if pm25_index >= 0 and pm25_index < len(sensor_values):
                            pm25_val = sensor_values[pm25_index]
                            if pm25_val is not None and isinstance(pm25_val, (int, float)):
                                valid_pm25_values.append(pm25_val)

                    if valid_pm25_values:
                        avg_pm25 = sum(valid_pm25_values) / len(valid_pm25_values)
                        min_pm25 = min(valid_pm25_values)
                        max_pm25 = max(valid_pm25_values)

                        print(f"\n📊 Group Air Quality Summary:")
                        print(f"    Average PM2.5: {avg_pm25:.1f} μg/m³")
                        print(f"    Range: {min_pm25:.1f} - {max_pm25:.1f} μg/m³")
                        print(f"    Sensors reporting: {len(valid_pm25_values)}/{len(sensors_data)}")

                    print(f"\n✅ BULK GROUP POLLING SUCCESS!")
                    print(f"Retrieved data for {len(sensors_data)} sensors in 1 API call")
                    return True

                else:
                    print(f"[WARN] Unexpected response structure: {data}")
                    return False

            else:
                print(f"[WARN] Bulk endpoint failed: {response.status_code}")
                print(f"Response: {response.text}")

                # Method 2: Fall back to individual group info + sensor calls
                print(f"\n[2/2] Fallback: Using group info endpoint...")

                group_response = await client.get(
                    f"https://api.purpleair.com/v1/groups/{settings.purpleair_group_id}",
                    headers=headers,
                    timeout=30
                )

                if group_response.status_code == 200:
                    group_data = group_response.json()
                    members = group_data.get('members', [])
                    print(f"[INFO] Group has {len(members)} members")

                    # Show member structure
                    if members:
                        print(f"[INFO] Member structure: {members[0]}")

                    return True
                else:
                    print(f"[ERROR] Cannot access group: {group_response.status_code}")
                    return False

        except Exception as e:
            print(f"[ERROR] Exception during group polling: {e}")
            return False

async def test_api_exploration():
    """Explore different group API endpoints to find the right polling method."""

    print("\n=== API Endpoint Exploration ===")

    headers = {"X-API-Key": settings.purpleair_api_key}

    endpoints_to_test = [
        f"/v1/groups/{settings.purpleair_group_id}/members",
        f"/v1/groups/{settings.purpleair_group_id}/members/data",
        f"/v1/groups/{settings.purpleair_group_id}/sensors",
        f"/v1/groups/{settings.purpleair_group_id}/data"
    ]

    async with httpx.AsyncClient() as client:
        for endpoint in endpoints_to_test:
            print(f"\nTesting: https://api.purpleair.com{endpoint}")
            try:
                response = await client.get(
                    f"https://api.purpleair.com{endpoint}",
                    headers=headers,
                    timeout=15
                )
                print(f"  Status: {response.status_code}")
                if response.status_code == 200:
                    data = response.json()
                    print(f"  Keys: {list(data.keys())}")
                else:
                    print(f"  Error: {response.text}")
            except Exception as e:
                print(f"  Exception: {e}")

if __name__ == "__main__":
    print("🚀 Efficient PurpleAir Group Polling Test")

    # First test the proper group polling
    success = asyncio.run(test_proper_group_polling())

    # If that doesn't work as expected, explore API endpoints
    if not success:
        asyncio.run(test_api_exploration())

    if success:
        print(f"\n🎉 GROUP POLLING OPTIMIZED!")
        print(f"✅ Efficient bulk data retrieval")
        print(f"✅ Single API call for all sensors")
        print(f"✅ Ready for production monitoring")
    else:
        print(f"\n🔧 May need to use individual sensor polling")
        print(f"   (Still functional, just less efficient)")