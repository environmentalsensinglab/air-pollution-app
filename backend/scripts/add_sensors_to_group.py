"""
Add Sensors to PurpleAir Group and Save Backup List

This script:
1. Adds all sensors from the modiin list to your group
2. Saves a backup JSON file with all sensor IDs
3. Validates all sensors were added
4. Shows current group members
"""

import os
import requests
import json
import time
from pathlib import Path
from datetime import datetime

# ===========================
# CONFIGURATION
# ===========================

# Your PurpleAir credentials (from backend/.env)
WRITE_API_KEY = "FBAC41E2-2601-11F1-B596-4201AC1DC123"  # From PURPLEAIR_WRITE_API_KEY
READ_API_KEY = "F81CDAF3-25F8-11F1-B596-4201AC1DC123"   # From PURPLEAIR_API_KEY
GROUP_ID = 2815  # Your group ID

BASE_URL = "https://api.purpleair.com/v1"
RATE_LIMIT = 0.1  # 100ms between requests (PurpleAir requirement)

# Your full sensor list
modiin_sensor_ids = [307436, 307450, 307432, 307430, 307440, 129311, 307420, 126887, 307444, 307414, 307434, 307448, 307442, 307446, 307422]

# Output directory
output_dir = Path(__file__).parent
backup_file = output_dir / "sensor_ids_backup.json"

# ===========================
# API FUNCTIONS
# ===========================

def add_sensor_to_group(group_id, sensor_id, write_key):
    """Add a sensor to a group."""
    url = f"{BASE_URL}/groups/{group_id}/members"
    headers = {"X-API-Key": write_key}
    params = {"group_id": group_id, "sensor_index": str(sensor_id)}

    try:
        response = requests.post(url, headers=headers, params=params, timeout=10)
        if response.status_code in [200, 201]:
            return True, None
        else:
            return False, f"HTTP {response.status_code}: {response.text}"
    except Exception as e:
        return False, str(e)


def get_group_members(group_id, read_key):
    """Get all members of a group."""
    url = f"{BASE_URL}/groups/{group_id}"
    headers = {"X-API-Key": read_key}
    params = {"group_id": group_id}

    try:
        response = requests.get(url, headers=headers, params=params, timeout=10)
        if response.status_code == 200:
            data = response.json()
            members = data.get("members", [])

            member_ids = []
            if isinstance(members, list):
                for member in members:
                    if isinstance(member, dict):
                        sensor_index = member.get("sensor_index")
                        if sensor_index:
                            member_ids.append(int(sensor_index))

            return member_ids, None
        else:
            return [], f"HTTP {response.status_code}: {response.text}"
    except Exception as e:
        return [], str(e)


def save_backup(sensor_ids, backup_file):
    """Save sensor IDs to a JSON backup file."""
    backup_data = {
        "group_id": GROUP_ID,
        "group_name": "Yuval Air Quality Monitoring",
        "sensor_count": len(sensor_ids),
        "sensor_ids": sorted(sensor_ids),
        "created_at": datetime.now().isoformat(),
        "note": "Backup of all sensors in the group. Use this if the group needs to be recreated."
    }

    with open(backup_file, "w") as f:
        json.dump(backup_data, f, indent=2)

    return backup_data


# ===========================
# MAIN
# ===========================

def main():
    print("=" * 80)
    print("PurpleAir Group - Add Sensors & Save Backup")
    print("=" * 80)
    print()

    # Validate credentials
    if not WRITE_API_KEY or not READ_API_KEY:
        print("❌ ERROR: API keys not configured")
        return

    print(f"✅ Configuration:")
    print(f"   Group ID: {GROUP_ID}")
    print(f"   Sensors to add: {len(modiin_sensor_ids)}")
    print(f"   Backup file: {backup_file}")
    print()

    # ===========================
    # STEP 1: Get current members
    # ===========================
    print("=" * 80)
    print("STEP 1: Check Current Group Members")
    print("=" * 80)
    print()

    current_members, error = get_group_members(GROUP_ID, READ_API_KEY)
    if error:
        print(f"❌ Failed to get current members: {error}")
        return

    print(f"✅ Current group members: {len(current_members)}")
    if current_members:
        print(f"   {sorted(current_members)}")
    print()

    # ===========================
    # STEP 2: Add new sensors
    # ===========================
    print("=" * 80)
    print("STEP 2: Add Sensors to Group")
    print("=" * 80)
    print()

    sensors_to_add = [s for s in modiin_sensor_ids if s not in current_members]
    already_in_group = [s for s in modiin_sensor_ids if s in current_members]

    if already_in_group:
        print(f"✅ Already in group ({len(already_in_group)}): {already_in_group}")

    if not sensors_to_add:
        print("✅ All sensors already in group!")
    else:
        print(f"📍 Adding {len(sensors_to_add)} new sensors...")
        print()

        added = 0
        failed = []

        for idx, sensor_id in enumerate(sensors_to_add, 1):
            success, error = add_sensor_to_group(GROUP_ID, sensor_id, WRITE_API_KEY)

            if success:
                added += 1
                status = "✅"
            else:
                failed.append((sensor_id, error))
                status = "❌"

            print(f"  [{idx:2d}/{len(sensors_to_add)}] {status} Sensor {sensor_id}: {error if error else 'Added'}")
            time.sleep(RATE_LIMIT)

        print()
        print(f"📊 Results: {added}/{len(sensors_to_add)} added successfully")

        if failed:
            print(f"❌ Failed ({len(failed)}):")
            for sensor_id, error in failed:
                print(f"   - {sensor_id}: {error}")

        print()

    # ===========================
    # STEP 3: Verify all sensors
    # ===========================
    print("=" * 80)
    print("STEP 3: Verify All Sensors Added")
    print("=" * 80)
    print()

    time.sleep(RATE_LIMIT)
    current_members, error = get_group_members(GROUP_ID, READ_API_KEY)

    if error:
        print(f"❌ Failed to verify: {error}")
        return

    print(f"✅ Final group size: {len(current_members)} sensors")

    missing = [s for s in modiin_sensor_ids if s not in current_members]
    if missing:
        print(f"⚠️  Missing sensors ({len(missing)}): {missing}")
    else:
        print(f"✅ All {len(modiin_sensor_ids)} sensors confirmed in group!")

    print()

    # ===========================
    # STEP 4: Save backup
    # ===========================
    print("=" * 80)
    print("STEP 4: Save Backup")
    print("=" * 80)
    print()

    backup_data = save_backup(current_members, backup_file)

    print(f"✅ Backup saved: {backup_file}")
    print()
    print(f"📋 Backup contains:")
    print(f"   - Group ID: {backup_data['group_id']}")
    print(f"   - Group name: {backup_data['group_name']}")
    print(f"   - Sensor count: {backup_data['sensor_count']}")
    print(f"   - Sensor IDs: {backup_data['sensor_ids']}")
    print(f"   - Created: {backup_data['created_at']}")
    print()

    # ===========================
    # Final Summary
    # ===========================
    print("=" * 80)
    print("SUMMARY")
    print("=" * 80)
    print()
    print(f"✅ Group ID: {GROUP_ID}")
    print(f"✅ Total sensors: {len(current_members)}")
    print(f"✅ Backup file: {backup_file}")
    print()
    print("To restore this group in the future:")
    print("1. Create new group (get new group ID)")
    print("2. Use sensor_ids from backup: " + str(backup_data['sensor_ids']))
    print("3. Add each sensor using this script")
    print()


if __name__ == "__main__":
    main()
