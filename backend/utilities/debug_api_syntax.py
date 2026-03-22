#!/usr/bin/env python3
"""
Debug PurpleAir group member API syntax.
Test different approaches to adding sensors to groups.
"""

import asyncio
import sys
import os
import httpx

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings

# Test with your group ID and one sensor
GROUP_ID = 2815  # Your group ID from the successful creation
TEST_SENSOR_ID = 307418  # First sensor to test

async def test_add_member_syntax():
    """Test different API syntaxes for adding members to PurpleAir groups."""

    print("=== PurpleAir Add Member API Test ===")
    print(f"Group ID: {GROUP_ID}")
    print(f"Test Sensor: {TEST_SENSOR_ID}")

    write_key = settings.purpleair_write_api_key or settings.purpleair_api_key

    base_headers = {
        "X-API-Key": write_key,
        "Content-Type": "application/json"
    }

    async with httpx.AsyncClient() as client:
        # Test 1: JSON body with sensor_index
        print("\n[Test 1] JSON body: {\"sensor_index\": sensor_id}")
        try:
            response = await client.post(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members",
                headers=base_headers,
                json={"sensor_index": TEST_SENSOR_ID},
                timeout=30
            )
            print(f"Status: {response.status_code}")
            print(f"Response: {response.text}")
        except Exception as e:
            print(f"Error: {e}")

        # Test 2: JSON body with members array
        print("\n[Test 2] JSON body: {\"members\": [sensor_id]}")
        try:
            response = await client.post(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members",
                headers=base_headers,
                json={"members": [TEST_SENSOR_ID]},
                timeout=30
            )
            print(f"Status: {response.status_code}")
            print(f"Response: {response.text}")
        except Exception as e:
            print(f"Error: {e}")

        # Test 3: Original URL path approach
        print(f"\n[Test 3] URL path: /groups/{GROUP_ID}/members/{TEST_SENSOR_ID}")
        try:
            response = await client.post(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members/{TEST_SENSOR_ID}",
                headers=base_headers,
                timeout=30
            )
            print(f"Status: {response.status_code}")
            print(f"Response: {response.text}")
        except Exception as e:
            print(f"Error: {e}")

        # Test 4: Bulk add - JSON body with multiple members
        print("\n[Test 4] Bulk add: {\"members\": [all_sensors]}")
        try:
            response = await client.post(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}/members",
                headers=base_headers,
                json={"members": [307418, 307422, 307448, 307434, 307444]},
                timeout=30
            )
            print(f"Status: {response.status_code}")
            print(f"Response: {response.text}")
        except Exception as e:
            print(f"Error: {e}")

        # Test 5: Check group info
        print(f"\n[Test 5] Check current group status")
        try:
            read_headers = {"X-API-Key": settings.purpleair_api_key}
            response = await client.get(
                f"https://api.purpleair.com/v1/groups/{GROUP_ID}",
                headers=read_headers,
                timeout=30
            )
            print(f"Status: {response.status_code}")
            if response.status_code == 200:
                group_data = response.json()
                members = group_data.get("members", [])
                print(f"Current members: {members} (count: {len(members)})")
            else:
                print(f"Response: {response.text}")
        except Exception as e:
            print(f"Error: {e}")

if __name__ == "__main__":
    print("🧪 Testing PurpleAir API Syntax")
    print("This will help us find the correct way to add sensors to groups.")
    asyncio.run(test_add_member_syntax())