#!/usr/bin/env python3
"""
Add remaining sensors to existing PurpleAir group 2815.
Since we know sensor 307418 is already added, add the other 4.
"""

import asyncio
import sys
import os
import httpx

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

# Your existing group and remaining sensors
GROUP_ID = 2815
REMAINING_SENSORS = [307422, 307448, 307434, 307444]  # 307418 already added

async def add_remaining_sensors():
    """Add the remaining 4 sensors to group 2815."""

    print("=== Adding Remaining Sensors to Group 2815 ===")
    print(f"Sensors to add: {REMAINING_SENSORS}")

    write_key = settings.purpleair_write_api_key or settings.purpleair_api_key
    read_headers = {"X-API-Key": settings.purpleair_api_key}
    write_headers = {
        "X-API-Key": write_key,
        "Content-Type": "application/json"
    }

    async with httpx.AsyncClient() as client:
        # Check current group status first
        print(f"\n[1/2] Checking current group status...")
        try:
            response = await client.get(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}",
                headers=read_headers,
                timeout=30
            )
            if response.status_code == 200:
                group_data = response.json()
                current_members = group_data.get("members", [])
                current_sensor_ids = [member["sensor_index"] for member in current_members]
                print(f"Current members: {current_sensor_ids} (count: {len(current_members)})")
            else:
                print(f"[ERROR] Cannot access group: {response.status_code}")
                return False
        except Exception as e:
            print(f"[ERROR] Exception checking group: {e}")
            return False

        # Add remaining sensors
        print(f"\n[2/2] Adding {len(REMAINING_SENSORS)} remaining sensors...")
        success_count = 0

        for i, sensor_id in enumerate(REMAINING_SENSORS, 1):
            print(f"  [{i}/{len(REMAINING_SENSORS)}] Adding sensor {sensor_id}...")

            # Check if sensor is already in group
            if sensor_id in current_sensor_ids:
                print(f"    [SKIP] Sensor {sensor_id} already in group")
                success_count += 1
                continue

            try:
                # Add sensor using correct API format
                sensor_data = {"sensor_index": sensor_id}
                add_response = await client.post(
                    f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members",
                    headers=write_headers,
                    json=sensor_data,
                    timeout=30
                )

                if add_response.status_code == 201:
                    print(f"    [OK] Sensor {sensor_id} added successfully")
                    success_count += 1
                else:
                    print(f"    [WARN] Failed to add sensor {sensor_id}: {add_response.status_code}")
                    print(f"           Response: {add_response.text}")

            except Exception as e:
                print(f"    [ERROR] Exception adding sensor {sensor_id}: {e}")

        # Verify final group status
        print(f"\n=== Final Verification ===")
        try:
            response = await client.get(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}",
                headers=read_headers,
                timeout=30
            )
            if response.status_code == 200:
                group_data = response.json()
                final_members = group_data.get("members", [])
                final_sensor_ids = [member["sensor_index"] for member in final_members]
                print(f"Final members: {final_sensor_ids}")
                print(f"Total sensors in group: {len(final_members)}")

                if len(final_members) == 5:
                    print(f"🎉 SUCCESS! All 5 sensors are now in the group!")
                    return True
                else:
                    print(f"⚠️ Partial success: {len(final_members)}/5 sensors in group")
                    return False
            else:
                print(f"[ERROR] Cannot verify group: {response.status_code}")
                return False
        except Exception as e:
            print(f"[ERROR] Exception verifying group: {e}")
            return False

if __name__ == "__main__":
    print("🔗 Adding Remaining Sensors to PurpleAir Group")
    success = asyncio.run(add_remaining_sensors())

    if success:
        print(f"\n✅ COMPLETE! Group 2815 now has all your sensors.")
        print(f"Ready for data polling and monitoring!")
    else:
        print(f"\n❌ Some issues occurred. Check the output above.")