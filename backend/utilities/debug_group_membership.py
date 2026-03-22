#!/usr/bin/env python3
"""
Debug group membership - check current status and add missing sensors individually.
"""

import asyncio
import sys
import os
import httpx
import time

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

GROUP_ID = 2815
ALL_SENSORS = [307418, 307422, 307448, 307434, 307444]

async def debug_group_membership():
    """Debug what's happening with group membership."""

    print("=== Group Membership Debug ===")

    read_headers = {"X-API-Key": settings.purpleair_api_key}
    write_headers = {
        "X-API-Key": settings.purpleair_write_api_key or settings.purpleair_api_key,
        "Content-Type": "application/json"
    }

    async with httpx.AsyncClient() as client:
        # Step 1: Check current group state
        print(f"[1/4] Current group status for group {GROUP_ID}:")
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
                print(f"  Current sensors: {current_sensor_ids}")
                print(f"  Member count: {len(current_members)}")

                # Show detailed member info
                for member in current_members:
                    print(f"    - Sensor {member['sensor_index']}: Member ID {member['id']}, Added {member['created']}")
            else:
                print(f"  ERROR: {response.status_code} - {response.text}")
                return False
        except Exception as e:
            print(f"  ERROR: {e}")
            return False

        # Step 2: Check which sensors are missing
        missing_sensors = [sid for sid in ALL_SENSORS if sid not in current_sensor_ids]
        print(f"\n[2/4] Missing sensors: {missing_sensors}")

        if not missing_sensors:
            print("  All sensors are already in the group!")
            return True

        # Step 3: Check if missing sensors are accessible
        print(f"\n[3/4] Verifying missing sensors are accessible:")
        accessible_missing = []
        for sensor_id in missing_sensors:
            try:
                response = await client.get(
                    f"https://api.purpleair.com/v1/sensors/{sensor_id}",
                    headers=read_headers,
                    timeout=30
                )
                if response.status_code == 200:
                    sensor_data = response.json()
                    name = sensor_data['sensor'].get('name', 'Unknown')
                    print(f"  ✅ Sensor {sensor_id} ({name}) - accessible")
                    accessible_missing.append(sensor_id)
                else:
                    print(f"  ❌ Sensor {sensor_id} - not accessible ({response.status_code})")
            except Exception as e:
                print(f"  ❌ Sensor {sensor_id} - error: {e}")

        if not accessible_missing:
            print("  No accessible missing sensors to add.")
            return True

        # Step 4: Add missing sensors one by one with delays
        print(f"\n[4/4] Adding {len(accessible_missing)} missing sensors (with delays):")
        success_count = 0

        for i, sensor_id in enumerate(accessible_missing, 1):
            print(f"  [{i}/{len(accessible_missing)}] Adding sensor {sensor_id}...")

            try:
                sensor_data = {"sensor_index": sensor_id}
                response = await client.post(
                    f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members",
                    headers=write_headers,
                    json=sensor_data,
                    timeout=30
                )

                if response.status_code == 201:
                    print(f"    ✅ Added successfully")
                    success_count += 1
                elif response.status_code == 409:
                    print(f"    ✅ Already in group (conflict)")
                    success_count += 1
                else:
                    print(f"    ❌ Failed: {response.status_code}")
                    print(f"       Response: {response.text}")

                # Add delay between additions
                if i < len(accessible_missing):
                    print(f"    ⏳ Waiting 2 seconds...")
                    await asyncio.sleep(2)

            except Exception as e:
                print(f"    ❌ Exception: {e}")

        # Step 5: Final verification
        print(f"\n=== Final Group Status ===")
        await asyncio.sleep(3)  # Wait a bit longer for API to settle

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
                final_sensor_ids.sort()
                ALL_SENSORS_SORTED = sorted(ALL_SENSORS)

                print(f"Expected: {ALL_SENSORS_SORTED}")
                print(f"Actual:   {final_sensor_ids}")
                print(f"Count: {len(final_members)}/5")

                if set(final_sensor_ids) == set(ALL_SENSORS):
                    print("🎉 SUCCESS! All sensors are in the group!")
                    return True
                else:
                    missing = set(ALL_SENSORS) - set(final_sensor_ids)
                    extra = set(final_sensor_ids) - set(ALL_SENSORS)
                    if missing:
                        print(f"❌ Still missing: {list(missing)}")
                    if extra:
                        print(f"ℹ️ Extra sensors: {list(extra)}")
                    return False
            else:
                print(f"ERROR: Cannot verify final status: {response.status_code}")
                return False
        except Exception as e:
            print(f"ERROR: Exception during final verification: {e}")
            return False

if __name__ == "__main__":
    print("🔍 PurpleAir Group Membership Debug")
    success = asyncio.run(debug_group_membership())

    if success:
        print(f"\n✅ Group setup is complete!")
    else:
        print(f"\n⚠️ Group setup has issues.")

    print(f"\nNext: Test data polling with: python test_polling.py")