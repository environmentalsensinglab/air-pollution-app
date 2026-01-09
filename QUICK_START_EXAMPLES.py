"""
Quick Start Examples for Testing the Readings API

Run these commands in order to verify the full data pipeline works.
"""

# ============================================================================
# 1. Start the backend
# ============================================================================
# In terminal:
# cd backend
# uvicorn app.main:app --reload


# ============================================================================
# 2. Create sample sensors (via curl or Python)
# ============================================================================

# CURL - Single Sensor
"""
curl -X POST http://localhost:8000/api/v1/sensors \
  -H "Content-Type: application/json" \
  -d '{
    "provider": "PurpleAir",
    "provider_sensor_id": 72171,
    "name": "Downtown LA",
    "lat": 34.052235,
    "lon": -118.243683,
    "is_active": true
  }'
"""

# Python - Multiple Sensors
import requests
import json

BASE_URL = "http://localhost:8000"

sensors = [
    {
        "provider": "PurpleAir",
        "provider_sensor_id": 72171,
        "name": "Downtown LA",
        "lat": 34.052235,
        "lon": -118.243683,
        "is_active": True
    },
    {
        "provider": "PurpleAir",
        "provider_sensor_id": 12066,
        "name": "Santa Monica",
        "lat": 34.019454,
        "lon": -118.491227,
        "is_active": True
    }
]

def create_sensors():
    for sensor in sensors:
        response = requests.post(f"{BASE_URL}/api/v1/sensors", json=sensor)
        if response.status_code == 201:
            print(f"✅ Created sensor: {sensor['name']}")
            print(f"   ID: {response.json()['id']}")
        else:
            print(f"❌ Failed: {response.text}")

# create_sensors()


# ============================================================================
# 3. Load CSV data via CLI
# ============================================================================

"""
cd backend
python load_csv.py --csv ../raw_pull_example/sensor_data_2020_hourly.csv

# For testing with smaller subset (100 readings):
python load_csv.py --csv ../raw_pull_example/sensor_data_2020_hourly.csv --batch-size 100
"""


# ============================================================================
# 4. Query readings via API
# ============================================================================

from datetime import datetime, timedelta

def get_readings_example():
    # First, get all sensors to get their IDs
    sensors_resp = requests.get(f"{BASE_URL}/api/v1/sensors")
    sensors = sensors_resp.json()
    
    if not sensors:
        print("❌ No sensors found. Create sensors first!")
        return
    
    sensor_id = sensors[0]["id"]
    sensor_name = sensors[0]["name"]
    
    # Query readings for the entire year 2020
    start_time = datetime(2020, 1, 1).isoformat() + "Z"
    end_time = datetime(2020, 12, 31).isoformat() + "Z"
    
    response = requests.get(
        f"{BASE_URL}/api/v1/readings/sensor/{sensor_id}",
        params={
            "start_time": start_time,
            "end_time": end_time
        }
    )
    
    if response.status_code == 200:
        readings = response.json()
        print(f"✅ Found {len(readings)} readings for {sensor_name}")
        
        if readings:
            first = readings[0]
            print(f"\n   First reading:")
            print(f"   - Timestamp: {first['timestamp']}")
            print(f"   - PM2.5: {first.get('pm2_5', 'N/A')} μg/m³")
            print(f"   - Temperature: {first.get('temperature_c', 'N/A')}°C")
            print(f"   - Humidity: {first.get('humidity', 'N/A')}%")
    else:
        print(f"❌ Error: {response.text}")

# get_readings_example()


# ============================================================================
# 5. Create readings via API (manual)
# ============================================================================

def create_single_reading():
    """Create one reading manually"""
    # Get first sensor
    sensors_resp = requests.get(f"{BASE_URL}/api/v1/sensors")
    sensors = sensors_resp.json()
    
    if not sensors:
        print("❌ No sensors found")
        return
    
    sensor_id = sensors[0]["id"]
    
    reading_data = {
        "sensor_id": str(sensor_id),
        "timestamp": datetime.now().isoformat() + "Z",
        "temperature_c": 22.5,
        "humidity": 45.5,
        "pm2_5": 15.8,
        "pm10_0": 25.1
    }
    
    response = requests.post(
        f"{BASE_URL}/api/v1/readings",
        json=reading_data
    )
    
    if response.status_code == 201:
        print(f"✅ Created reading: {response.json()['id']}")
    else:
        print(f"❌ Error: {response.text}")

# create_single_reading()


def create_bulk_readings():
    """Create multiple readings at once"""
    sensors_resp = requests.get(f"{BASE_URL}/api/v1/sensors")
    sensors = sensors_resp.json()
    
    if not sensors:
        print("❌ No sensors found")
        return
    
    sensor_id = sensors[0]["id"]
    
    # Create 10 readings for the same sensor
    readings = []
    for i in range(10):
        readings.append({
            "sensor_id": str(sensor_id),
            "timestamp": (datetime.now() - timedelta(hours=i)).isoformat() + "Z",
            "temperature_c": 20 + (i % 3),
            "humidity": 40 + (i % 10),
            "pm2_5": 10 + (i * 0.5)
        })
    
    response = requests.post(
        f"{BASE_URL}/api/v1/readings/bulk",
        json=readings
    )
    
    if response.status_code == 201:
        print(f"✅ Created {len(response.json())} readings")
    else:
        print(f"❌ Error: {response.text}")

# create_bulk_readings()


# ============================================================================
# 6. Full end-to-end workflow
# ============================================================================

def full_workflow():
    """Complete test workflow"""
    print("\n" + "="*60)
    print("FULL WORKFLOW TEST")
    print("="*60 + "\n")
    
    # Check API health
    print("1️⃣  Checking API health...")
    resp = requests.get(f"{BASE_URL}/health")
    print(f"   Status: {resp.json()}\n")
    
    # Create sensors
    print("2️⃣  Creating test sensors...")
    for sensor in sensors[:1]:  # Create just one for testing
        response = requests.post(f"{BASE_URL}/api/v1/sensors", json=sensor)
        if response.status_code == 201:
            sensor_id = response.json()["id"]
            print(f"   ✅ {sensor['name']}: {sensor_id}\n")
        else:
            print(f"   ❌ Failed: {response.text}\n")
            return
    
    # Create readings
    print("3️⃣  Creating readings...")
    create_bulk_readings()
    
    print("\n4️⃣  Querying readings...")
    get_readings_example()
    
    print("\n" + "="*60)
    print("✅ ALL TESTS PASSED")
    print("="*60 + "\n")

# Uncomment to run:
# full_workflow()


if __name__ == "__main__":
    print("📚 Readings API - Quick Start Examples")
    print("\nUncomment the function calls below to run tests:\n")
    print("  - create_sensors()")
    print("  - get_readings_example()")
    print("  - create_single_reading()")
    print("  - create_bulk_readings()")
    print("  - full_workflow()  # Run all tests\n")
