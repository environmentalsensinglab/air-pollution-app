# Data Ingestion & Readings Workflow

## Overview
This guide explains how to load PurpleAir sensor readings data into the system using the new CSV ingestion pipeline.

---

## Prerequisites

1. **Start Infrastructure**
   ```bash
   cd infra
   docker compose up -d
   cd ../backend
   uvicorn app.main:app --reload
   ```

2. **Create Sensors First**
   - Populate the `sensors` table via API or database
   - Each sensor must have a `provider_sensor_id` (PurpleAir sensor index)
   - Example: 
     ```json
     POST /api/v1/sensors
     {
       "provider": "PurpleAir",
       "provider_sensor_id": 72171,
       "name": "Downtown LA",
       "lat": 34.052,
       "lon": -118.243,
       "is_active": true
     }
     ```

---

## Method 1: CLI Bulk Load (Recommended for Large Files)

### Step 1: Prepare CSV
Place your PurpleAir CSV in `raw_pull_example/` or any accessible location.

**Expected CSV Format:**
```
sensor_index,time_stamp,humidity,temperature,0.3_um_count,0.5_um_count,1.0_um_count,2.5_um_count,5.0_um_count,10.0_um_count
72171,1604188800,34.7,28.314,1645.398,476.394,78.969,6.222,0.96,0.429
12066,1604188800,25.2,31.667,4025.389,1304.473,250.433,19.156,3.980,1.065
```

### Step 2: Run Load Script
```bash
cd backend
python load_csv.py --csv ../raw_pull_example/sensor_data_2020_hourly.csv
```

**Options:**
- `--csv`: Path to CSV file (required)
- `--batch-size`: Readings per batch insert (default: 1000)

**Example Output:**
```
📊 Loading sensors from database...
✅ Found 250 sensors in database
📖 Parsing CSV: ../raw_pull_example/sensor_data_2020_hourly.csv
✅ Parsed 125000 readings from CSV
📝 Inserting batch 1 (1000 readings)...
✅ Batch 1 inserted successfully
...
🎉 Successfully loaded 125000 readings!
```

---

## Method 2: API Bulk Insert (Programmatic)

### Single Reading
```bash
POST /api/v1/readings
Content-Type: application/json

{
  "sensor_id": "123e4567-e89b-12d3-a456-426614174000",
  "timestamp": "2024-01-01T12:00:00Z",
  "temperature_c": 22.5,
  "humidity": 45.5,
  "pm2_5": 15.8,
  "pm0_3_um_count": 1000
}
```

### Bulk Readings (Efficient for Batch Operations)
```bash
POST /api/v1/readings/bulk
Content-Type: application/json

[
  {
    "sensor_id": "123e4567-e89b-12d3-a456-426614174000",
    "timestamp": "2024-01-01T12:00:00Z",
    "temperature_c": 22.5,
    "humidity": 45.5
  },
  {
    "sensor_id": "123e4567-e89b-12d3-a456-426614174000",
    "timestamp": "2024-01-01T13:00:00Z",
    "temperature_c": 23.1,
    "humidity": 46.2
  }
]
```

---

## Method 3: Python Code (for Custom Processing)

```python
from pathlib import Path
from app.core.database import AsyncSessionLocal
from app.repositories.reading import ReadingRepository
from app.services.ingestion import parse_purpleair_csv
from app.models.sensor import Sensor
from sqlalchemy import select

# Build sensor mapping
async def get_sensor_mapping():
    async with AsyncSessionLocal() as session:
        result = await session.execute(select(Sensor))
        sensors = result.scalars().all()
        return {s.provider_sensor_id: s.id for s in sensors}

# Parse and insert
async def load_readings():
    mapping = await get_sensor_mapping()
    csv_path = Path("../raw_pull_example/sensor_data_2020_hourly.csv")
    
    # Parse CSV
    readings_data = parse_purpleair_csv(csv_path, sensor_mapping=mapping)
    
    # Insert into DB
    async with AsyncSessionLocal() as session:
        repo = ReadingRepository(session)
        await repo.create_bulk(readings_data)
    
    print(f"✅ Loaded {len(readings_data)} readings")

# Run
import asyncio
asyncio.run(load_readings())
```

---

## Querying Readings

### Get All Readings for a Sensor (Date Range)
```bash
GET /api/v1/readings/sensor/123e4567-e89b-12d3-a456-426614174000?start_time=2024-01-01T00:00:00Z&end_time=2024-01-31T23:59:59Z
```

**Response:**
```json
[
  {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "sensor_id": "123e4567-e89b-12d3-a456-426614174000",
    "timestamp": "2024-01-01T12:00:00Z",
    "temperature_c": 22.5,
    "humidity": 45.5,
    "pm2_5": 15.8,
    "pm0_3_um_count": 1000
  }
]
```

---

## Architecture

```
CSV File
  ↓
parse_purpleair_csv()  (services/ingestion.py)
  ↓
List[ReadingCreate]  (Pydantic schemas)
  ↓
ReadingRepository.create_bulk()  (repositories/reading.py)
  ↓
PostgreSQL (readings table)
```

### Key Components
- **`services/ingestion.py`**: CSV parsing, data transformation
- **`repositories/reading.py`**: Database operations (CRUD, bulk insert)
- **`api/v1/readings.py`**: FastAPI endpoints
- **`load_csv.py`**: CLI utility for one-time batch loads

---

## Performance Notes

- **Batch Size**: Default 1000 readings per database commit
  - Adjust `--batch-size` in `load_csv.py` based on available memory
  - Smaller batches = less memory, slower; larger batches = more memory, faster
  
- **Indexes**: `readings` table has indexes on:
  - `sensor_id` (for quick lookups by sensor)
  - `timestamp` (for time-range queries)
  
- **CSV Parsing**: Uses pandas for efficient reading
  - Handles missing values gracefully (converts to NULL in DB)
  - Flexible column mapping (matches PurpleAir export format)

---

## Troubleshooting

### "CSV file not found"
```python
# Make sure path is absolute or relative to where you run the command
python load_csv.py --csv /absolute/path/to/file.csv
```

### "No readings to insert"
- Check that sensors exist in DB: `GET /api/v1/sensors`
- Verify CSV sensor_index values match DB `provider_sensor_id`
- Ensure CSV has required columns: `sensor_index`, `time_stamp`

### Duplicate Key Errors
- Readings don't have a unique constraint; duplicates will be inserted
- If you need idempotency, add a unique index on (sensor_id, timestamp) first

### Memory Issues with Large Files
```bash
# Use smaller batch size
python load_csv.py --csv large_file.csv --batch-size 100
```

---

## Next Steps

1. ✅ Load historical data via `load_csv.py`
2. ⬜ Implement **scheduled ingestion** (Celery tasks) for continuous data pulls
3. ⬜ Add **AQI calculation** service to compute health indices
4. ⬜ Build **mobile/web frontends** to visualize readings
5. ⬜ Implement **routing optimization** based on pollution levels
