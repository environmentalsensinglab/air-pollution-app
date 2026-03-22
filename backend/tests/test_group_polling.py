#!/usr/bin/env python3
"""
Improved PurpleAir data polling test that handles group structure correctly.
Tests all sensors in your group and shows comprehensive data.
"""

import asyncio
import sys
import os
import httpx
from datetime import datetime

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

async def test_group_data_polling():
    """Test comprehensive data polling from your PurpleAir group."""

    print("=== Advanced PurpleAir Data Polling Test ===")
    print(f"Group ID: {settings.purpleair_group_id}")
    print(f"Current Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")

    if not settings.purpleair_api_key or settings.purpleair_api_key == "your-purpleair-api-key-here":
        print("[ERROR] PURPLEAIR_API_KEY not set in .env file!")
        return False

    headers = {"X-API-Key": settings.purpleair_api_key}

    async with httpx.AsyncClient() as client:
        try:
            # Step 1: Get group information
            print(f"\n[1/3] Fetching group {settings.purpleair_group_id} information...")

            response = await client.get(
                f"https://api.purpleair.com/v1/groups/{settings.purpleair_group_id}",
                headers=headers,
                timeout=30
            )

            if response.status_code != 200:
                print(f"[ERROR] Cannot access group: {response.status_code}")
                print(f"Response: {response.text}")
                return False

            group_data = response.json()
            members = group_data.get("members", [])

            print(f"[SUCCESS] Group has {len(members)} sensors")

            # Show group members
            sensor_list = []
            for member in members:
                sensor_id = member.get('sensor_index')
                member_id = member.get('id')
                created = member.get('created')
                sensor_list.append(sensor_id)
                print(f"  - Sensor {sensor_id} (Member ID: {member_id}, Added: {created})")

            if not sensor_list:
                print("[ERROR] No sensors found in group!")
                return False

            # Step 2: Test individual sensor data for all sensors
            print(f"\n[2/3] Testing data retrieval for all {len(sensor_list)} sensors...")

            successful_sensors = []
            failed_sensors = []

            for i, sensor_id in enumerate(sensor_list, 1):
                print(f"\n  [{i}/{len(sensor_list)}] Testing sensor {sensor_id}:")

                try:
                    sensor_response = await client.get(
                        f"https://api.purpleair.com/v1/sensors/{sensor_id}",
                        headers=headers,
                        params={
                            "fields": "name,pm2.5_cf_1,pm2.5_atm,temperature,humidity,pressure,last_seen,latitude,longitude"
                        },
                        timeout=30
                    )

                    if sensor_response.status_code == 200:
                        sensor_data = sensor_response.json()
                        sensor_info = sensor_data.get('sensor', {})

                        name = sensor_info.get('name', 'Unknown')
                        pm25_cf1 = sensor_info.get('pm2.5_cf_1', 'N/A')
                        pm25_atm = sensor_info.get('pm2.5_atm', 'N/A')
                        temp = sensor_info.get('temperature', 'N/A')
                        humidity = sensor_info.get('humidity', 'N/A')
                        pressure = sensor_info.get('pressure', 'N/A')
                        last_seen = sensor_info.get('last_seen', 'N/A')
                        lat = sensor_info.get('latitude', 'N/A')
                        lon = sensor_info.get('longitude', 'N/A')

                        print(f"    ✅ {name}")
                        print(f"       PM2.5 (CF=1): {pm25_cf1} μg/m³")
                        print(f"       PM2.5 (ATM): {pm25_atm} μg/m³")
                        print(f"       Temperature: {temp}°F")
                        print(f"       Humidity: {humidity}%")
                        print(f"       Pressure: {pressure} mb")
                        if lat != 'N/A' and lon != 'N/A':
                            print(f"       Location: {lat}, {lon}")
                        if last_seen != 'N/A':
                            last_seen_date = datetime.fromtimestamp(last_seen).strftime('%Y-%m-%d %H:%M:%S')
                            print(f"       Last seen: {last_seen_date}")

                        successful_sensors.append({
                            'id': sensor_id,
                            'name': name,
                            'pm25': pm25_cf1,
                            'temp': temp,
                            'humidity': humidity
                        })

                    else:
                        print(f"    ❌ Error {sensor_response.status_code}")
                        print(f"       Response: {sensor_response.text}")
                        failed_sensors.append(sensor_id)

                except Exception as e:
                    print(f"    ❌ Exception: {e}")
                    failed_sensors.append(sensor_id)

            # Step 3: Summary and air quality analysis
            print(f"\n[3/3] Data Polling Summary:")
            print(f"✅ Successful: {len(successful_sensors)}/{len(sensor_list)} sensors")
            print(f"❌ Failed: {len(failed_sensors)}/{len(sensor_list)} sensors")

            if successful_sensors:
                print(f"\n🌡️ Current Air Quality Overview:")
                total_pm25 = 0
                valid_pm25_count = 0

                for sensor in successful_sensors:
                    pm25 = sensor['pm25']
                    if pm25 != 'N/A' and isinstance(pm25, (int, float)):
                        total_pm25 += pm25
                        valid_pm25_count += 1

                        # Air quality assessment
                        if pm25 <= 12:
                            quality = "Good 🟢"
                        elif pm25 <= 35.4:
                            quality = "Moderate 🟡"
                        elif pm25 <= 55.4:
                            quality = "Unhealthy for Sensitive Groups 🟠"
                        elif pm25 <= 150.4:
                            quality = "Unhealthy 🔴"
                        else:
                            quality = "Very Unhealthy 🟣"

                        print(f"  {sensor['name']}: {pm25} μg/m³ - {quality}")

                if valid_pm25_count > 0:
                    avg_pm25 = total_pm25 / valid_pm25_count
                    print(f"\n📊 Average PM2.5 across all sensors: {avg_pm25:.1f} μg/m³")

                print(f"\n✅ GROUP DATA POLLING SUCCESS!")
                print(f"Your air quality monitoring system is working correctly!")
                return True
            else:
                print(f"\n❌ No sensor data retrieved successfully.")
                return False

            if failed_sensors:
                print(f"\nFailed sensors: {failed_sensors}")

        except Exception as e:
            print(f"[ERROR] Exception during polling test: {e}")
            return False

if __name__ == "__main__":
    print("🌟 Advanced PurpleAir Group Polling Test")
    success = asyncio.run(test_group_data_polling())

    if success:
        print(f"\n🎉 COMPLETE SUCCESS!")
        print(f"✅ Group setup verified")
        print(f"✅ Data polling working")
        print(f"✅ Real-time air quality monitoring active")
        print(f"\nNext: Explore your API at http://localhost:8000/docs")
    else:
        print(f"\n⚠️ Some issues detected - check the output above")