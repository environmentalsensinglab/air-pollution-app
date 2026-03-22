#!/usr/bin/env python3
"""
Create PurpleAir Group and Add Your 5 Sensors

INSTRUCTIONS:
1. Replace YOUR_SENSOR_IDS below with your 5 actual sensor indices
2. Replace YOUR_GROUP_NAME with what you want to name your group
3. Make sure your PURPLEAIR_API_KEY is set in .env file
4. Run: python create_group.py
"""

import asyncio
import sys
import os
import httpx

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

# ============================================================================
# CUSTOMIZE THESE VALUES:
# ============================================================================

# Replace these with your actual PurpleAir sensor indices (numbers)
YOUR_SENSOR_IDS = [
    307418,  # Replace with your sensor ID
    307422,  # Replace with your sensor ID
    307448,  # Replace with your sensor ID
    307434,  # Replace with your sensor ID
    307444   # Replace with your sensor ID
]

# Name for your monitoring group
YOUR_GROUP_NAME = "Yuval Air Quality Monitoring"
YOUR_GROUP_DESCRIPTION = "Air quality sensors for monitoring project"

# ============================================================================

async def create_purpleair_group():
    """Create a PurpleAir group and add your sensors to it."""

    print("=== PurpleAir Group Creation ===")

    # Use write key for group operations
    write_key = settings.purpleair_write_api_key or settings.purpleair_api_key
    print(f"Write API Key: {write_key[:8]}...")
    print(f"Group Name: {YOUR_GROUP_NAME}")
    print(f"Sensors to add: {YOUR_SENSOR_IDS}")

    if not write_key or write_key == "":
        print("[ERROR] Please set PURPLEAIR_WRITE_API_KEY in .env file!")
        return

    if YOUR_SENSOR_IDS[0] == 12345:
        print("[ERROR] Please replace YOUR_SENSOR_IDS with your real sensor IDs!")
        return

    headers = {
        "X-API-Key": write_key,
        "Content-Type": "application/json"
    }

    async with httpx.AsyncClient() as client:
        try:
            # Step 1: Create the group
            print("\n[1/3] Creating PurpleAir group...")
            group_data = {
                "name": YOUR_GROUP_NAME,
                "description": YOUR_GROUP_DESCRIPTION,
                "location_type": 0  # 0 = Outside, 1 = Inside
            }

            response = await client.post(
                "https://api.purpleair.com/v1/groups",
                headers=headers,
                json=group_data,
                timeout=30
            )

            if response.status_code != 201:
                print(f"[ERROR] Failed to create group: {response.status_code}")
                print(f"Response: {response.text}")
                return

            group_info = response.json()
            group_id = group_info["group_id"]
            print(f"[SUCCESS] Group created! Group ID: {group_id}")

            # Step 2: Verify sensors exist and add them
            print(f"\n[2/3] Adding {len(YOUR_SENSOR_IDS)} sensors to group...")

            # Headers for reading sensor info (use read key)
            read_headers = {"X-API-Key": settings.purpleair_api_key}

            for i, sensor_id in enumerate(YOUR_SENSOR_IDS, 1):
                print(f"  [{i}/{len(YOUR_SENSOR_IDS)}] Adding sensor {sensor_id}...")

                # Verify sensor exists first (use read key)
                sensor_response = await client.get(
                    f"https://api.purpleair.com/v1/sensors/{sensor_id}",
                    headers=read_headers,
                    timeout=30
                )

                if sensor_response.status_code != 200:
                    print(f"    [WARN] Sensor {sensor_id} not found or inaccessible")
                    continue

                # Add sensor to group (use write key)
                sensor_data = {"sensor_index": sensor_id}
                add_response = await client.post(
                    f"https://api.purpleair.com/v1/groups/{group_id}/members",
                    headers=headers,  # write key headers
                    json=sensor_data,
                    timeout=30
                )

                if add_response.status_code == 201:
                    print(f"    [OK] Sensor {sensor_id} added successfully")
                else:
                    print(f"    [WARN] Failed to add sensor {sensor_id}: {add_response.status_code}")
                    print(f"           Response: {add_response.text}")
                    # Try to debug the issue
                    if add_response.status_code == 415:
                        print("           Issue: Unsupported Media Type - API expects different format")
                    elif add_response.status_code == 400:
                        print("           Issue: Bad Request - check sensor ID or API syntax")
                    elif add_response.status_code == 403:
                        print("           Issue: Forbidden - check API key permissions or sensor ownership")

            # Step 3: Verify group and show summary
            print(f"\n[3/3] Verifying group {group_id}...")
            final_response = await client.get(
                f"https://api.purpleair.com/v1/groups/{group_id}",
                headers=read_headers,  # use read key for verification
                timeout=30
            )

            if final_response.status_code == 200:
                group_details = final_response.json()
                member_count = len(group_details.get("members", []))
                print(f"[SUCCESS] Group verified with {member_count} sensors")

                # Update .env file with the group ID
                print(f"\n[INFO] Add this to your .env file:")
                print(f"PURPLEAIR_GROUP_ID={group_id}")

                return group_id
            else:
                print(f"[WARN] Could not verify group: {final_response.status_code}")
                return group_id

        except Exception as e:
            print(f"[ERROR] Exception occurred: {e}")
            return None

if __name__ == "__main__":
    print("🌟 PurpleAir Group Creator")
    print("Make sure to customize YOUR_SENSOR_IDS before running!")

    # Confirm before proceeding
    response = input("\nReady to create group? (y/N): ")
    if response.lower() != 'y':
        print("Cancelled.")
        sys.exit(0)

    group_id = asyncio.run(create_purpleair_group())

    if group_id:
        print(f"\n✅ SUCCESS!")
        print(f"Group ID: {group_id}")
        print(f"Next: Add 'PURPLEAIR_GROUP_ID={group_id}' to your .env file")
    else:
        print(f"\n❌ FAILED!")
        print("Check your API key and sensor IDs")