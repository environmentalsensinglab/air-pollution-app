#!/usr/bin/env python3
"""
PurpleAir Group Setup Script

Automates the creation of PurpleAir groups and adding sensors programmatically.
Run this before starting your air quality monitoring system.

USAGE:
    python scripts/setup_purpleair_group.py \\
        --api-key YOUR_API_KEY \\
        --group-name "Air Quality Research" \\
        --sensors 72171,85436,91234

REQUIREMENTS:
    - PurpleAir API key with write permissions
    - Internet connection
    - httpx library (pip install httpx)
"""

import argparse
import asyncio
import sys
from typing import List, Optional
import json

try:
    import httpx
except ImportError:
    print("❌ Error: httpx library not found. Install with: pip install httpx")
    sys.exit(1)


class PurpleAirGroupManager:
    """Manages PurpleAir groups and members programmatically."""

    def __init__(self, api_key: str):
        self.api_key = api_key
        self.base_url = "https://api.purpleair.com/v1"
        self.headers = {
            "X-API-Key": api_key,
            "Content-Type": "application/json"
        }

    async def validate_api_key(self) -> bool:
        """Test if API key is valid and has required permissions."""
        try:
            async with httpx.AsyncClient() as client:
                response = await client.get(
                    f"{self.base_url}/keys",
                    headers={"X-API-Key": self.api_key}
                )

                if response.status_code == 200:
                    data = response.json()
                    print(f"✅ API key validated. Type: {data.get('api_key_type', 'Unknown')}")
                    return True
                else:
                    print(f"❌ API key validation failed: {response.status_code} {response.text}")
                    return False

        except Exception as e:
            print(f"❌ Error validating API key: {e}")
            return False

    async def create_group(self, name: str, description: str = None) -> Optional[dict]:
        """Create a new PurpleAir group."""
        try:
            payload = {
                "name": name
            }
            if description:
                payload["description"] = description

            async with httpx.AsyncClient() as client:
                response = await client.post(
                    f"{self.base_url}/groups",
                    headers=self.headers,
                    json=payload,
                    timeout=30.0
                )

                if response.status_code in [200, 201]:
                    group_data = response.json()
                    print(f"✅ Group created successfully!")
                    print(f"   Group ID: {group_data.get('group_id')}")
                    print(f"   Name: {group_data.get('name')}")
                    return group_data
                else:
                    print(f"❌ Group creation failed: {response.status_code}")
                    print(f"   Response: {response.text}")
                    return None

        except Exception as e:
            print(f"❌ Error creating group: {e}")
            return None

    async def list_groups(self) -> List[dict]:
        """List all groups owned by the API key."""
        try:
            async with httpx.AsyncClient() as client:
                response = await client.get(
                    f"{self.base_url}/groups",
                    headers=self.headers,
                    timeout=30.0
                )

                if response.status_code == 200:
                    data = response.json()
                    groups = data.get('data', []) if isinstance(data.get('data'), list) else []
                    print(f"📊 Found {len(groups)} existing groups")
                    return groups
                else:
                    print(f"❌ Failed to list groups: {response.status_code} {response.text}")
                    return []

        except Exception as e:
            print(f"❌ Error listing groups: {e}")
            return []

    async def add_sensor_to_group(self, group_id: int, sensor_index: int) -> bool:
        """Add a sensor to an existing group."""
        try:
            payload = {
                "sensor_index": sensor_index
            }

            async with httpx.AsyncClient() as client:
                response = await client.post(
                    f"{self.base_url}/groups/{group_id}/members",
                    headers=self.headers,
                    json=payload,
                    timeout=30.0
                )

                if response.status_code in [200, 201]:
                    print(f"✅ Added sensor {sensor_index} to group {group_id}")
                    return True
                elif response.status_code == 409:
                    print(f"ℹ️  Sensor {sensor_index} already in group {group_id}")
                    return True
                else:
                    print(f"❌ Failed to add sensor {sensor_index}: {response.status_code} {response.text}")
                    return False

        except Exception as e:
            print(f"❌ Error adding sensor {sensor_index}: {e}")
            return False

    async def verify_sensor_exists(self, sensor_index: int) -> bool:
        """Check if a sensor exists and is accessible."""
        try:
            async with httpx.AsyncClient() as client:
                response = await client.get(
                    f"{self.base_url}/sensors/{sensor_index}",
                    headers=self.headers,
                    timeout=30.0
                )

                if response.status_code == 200:
                    data = response.json()
                    sensor_data = data.get('sensor', {})
                    print(f"✅ Sensor {sensor_index} found: {sensor_data.get('name', 'Unknown name')}")
                    return True
                else:
                    print(f"❌ Sensor {sensor_index} not found or not accessible: {response.status_code}")
                    return False

        except Exception as e:
            print(f"❌ Error checking sensor {sensor_index}: {e}")
            return False

    async def get_group_members(self, group_id: int) -> List[dict]:
        """Get all members of a group."""
        try:
            async with httpx.AsyncClient() as client:
                response = await client.get(
                    f"{self.base_url}/groups/{group_id}/members",
                    headers=self.headers,
                    timeout=30.0
                )

                if response.status_code == 200:
                    data = response.json()
                    members = data.get('data', [])
                    print(f"📊 Group {group_id} has {len(members)} members")
                    return members
                else:
                    print(f"❌ Failed to get group members: {response.status_code} {response.text}")
                    return []

        except Exception as e:
            print(f"❌ Error getting group members: {e}")
            return []


def parse_sensor_list(sensor_string: str) -> List[int]:
    """Parse comma-separated sensor indices."""
    try:
        sensors = [int(s.strip()) for s in sensor_string.split(',') if s.strip()]
        return sensors
    except ValueError as e:
        print(f"❌ Invalid sensor format: {e}")
        return []


async def main():
    """Main application entry point."""
    parser = argparse.ArgumentParser(
        description="Create PurpleAir group and add sensors programmatically",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    # Create new group and add sensors
    python scripts/setup_purpleair_group.py \\
        --api-key 12345678-ABCD-1234-EFGH-1234567890AB \\
        --group-name "Air Quality Research" \\
        --sensors 72171,85436,91234

    # List existing groups only
    python scripts/setup_purpleair_group.py \\
        --api-key 12345678-ABCD-1234-EFGH-1234567890AB \\
        --list-only

    # Add sensors to existing group
    python scripts/setup_purpleair_group.py \\
        --api-key 12345678-ABCD-1234-EFGH-1234567890AB \\
        --group-id 12345 \\
        --sensors 99999,88888

Typical Workflow:
    1. Get PurpleAir API key from https://develop.purpleair.com/
    2. Find sensor numbers on https://map.purpleair.com/
    3. Run this script to create group and add sensors
    4. Copy group ID to .env file (PURPLEAIR_GROUP_ID=12345)
    5. Start your monitoring system
        """
    )

    parser.add_argument(
        "--api-key",
        required=True,
        help="PurpleAir API key from develop.purpleair.com"
    )

    parser.add_argument(
        "--group-name",
        help="Name for the new group (required unless using --group-id)"
    )

    parser.add_argument(
        "--group-description",
        default="Sensors for air quality monitoring project",
        help="Description for the new group"
    )

    parser.add_argument(
        "--group-id",
        type=int,
        help="Use existing group ID instead of creating new group"
    )

    parser.add_argument(
        "--sensors",
        help="Comma-separated list of sensor indices (e.g., 72171,85436,91234)"
    )

    parser.add_argument(
        "--list-only",
        action="store_true",
        help="List existing groups and exit"
    )

    args = parser.parse_args()

    print("🌐 PurpleAir Group Setup Tool")
    print("=" * 40)

    # Initialize group manager
    manager = PurpleAirGroupManager(args.api_key)

    # Validate API key
    if not await manager.validate_api_key():
        print("💥 Setup failed: Invalid API key")
        sys.exit(1)

    # List existing groups
    existing_groups = await manager.list_groups()
    if existing_groups:
        print("\\n📋 Your existing groups:")
        for group in existing_groups:
            print(f"   ID: {group.get('group_id', 'Unknown')} | Name: {group.get('name', 'Unknown')}")

    if args.list_only:
        print("\\nℹ️  List complete. Use --group-id or --group-name to manage groups.")
        sys.exit(0)

    # Determine group to use
    group_id = None

    if args.group_id:
        # Use existing group
        group_id = args.group_id
        print(f"\\n🎯 Using existing group ID: {group_id}")
    elif args.group_name:
        # Create new group
        print(f"\\n🔨 Creating new group: {args.group_name}")
        group_data = await manager.create_group(args.group_name, args.group_description)
        if group_data:
            group_id = group_data.get('group_id')
        else:
            print("💥 Setup failed: Could not create group")
            sys.exit(1)
    else:
        print("❌ Error: Must specify either --group-name (to create) or --group-id (to use existing)")
        sys.exit(1)

    # Add sensors if provided
    if args.sensors and group_id:
        sensor_indices = parse_sensor_list(args.sensors)
        if not sensor_indices:
            print("💥 Setup failed: Invalid sensor list format")
            sys.exit(1)

        print(f"\\n📡 Adding {len(sensor_indices)} sensors to group {group_id}")

        success_count = 0
        for sensor_index in sensor_indices:
            print(f"\\n🔍 Processing sensor {sensor_index}...")

            # Verify sensor exists
            if await manager.verify_sensor_exists(sensor_index):
                # Add to group
                if await manager.add_sensor_to_group(group_id, sensor_index):
                    success_count += 1

            # Rate limiting - PurpleAir recommends 100ms between requests
            await asyncio.sleep(0.1)

        print(f"\\n📊 Summary: {success_count}/{len(sensor_indices)} sensors added successfully")

    # Show final group status
    if group_id:
        print(f"\\n🎉 Group setup complete!")
        print(f"   Group ID: {group_id}")

        members = await manager.get_group_members(group_id)
        if members:
            print(f"   Members: {len(members)} sensors")
            for member in members[:5]:  # Show first 5
                print(f"     - Sensor {member.get('sensor_index')}: {member.get('name', 'Unknown')}")
            if len(members) > 5:
                print(f"     ... and {len(members) - 5} more")

        print(f"\\n🔧 Next steps:")
        print(f"   1. Add this to your .env file:")
        print(f"      PURPLEAIR_GROUP_ID={group_id}")
        print(f"   2. Start your monitoring system")
        print(f"   3. Check group members endpoint:")
        print(f"      curl -H 'X-API-Key: {args.api_key}' '{manager.base_url}/groups/{group_id}/members'")


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\\n\\n⚠️  Setup cancelled by user")
        sys.exit(1)
    except Exception as e:
        print(f"\\n💥 Unexpected error: {e}")
        sys.exit(1)