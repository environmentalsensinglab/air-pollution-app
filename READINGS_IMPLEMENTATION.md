# Readings API & CSV Ingestion - Implementation Summary

## What Was Built

### 1. **Reading Data Model** ✅
- [models/reading.py](backend/app/models/reading.py): SQLAlchemy ORM model with:
  - `id` (UUID, primary key)
  - `sensor_id` (FK to Sensor)
  - `timestamp` (indexed for time-range queries)
  - Air quality fields: `pm1_0`, `pm2_5`, `pm10_0`
  - Weather fields: `temperature_c`, `humidity`, `pressure`
  - Particle counts: `pm0_3_um_count` through `pm10_0_um_count`

### 2. **Reading Repository** ✅
- [repositories/reading.py](backend/app/repositories/reading.py): Data access layer with:
  - `create()`: Single reading insert
  - `create_bulk()`: Efficient batch insert (for CSV import)
  - `get_for_sensor()`: Time-range queries (start_time, end_time)

### 3. **Reading Schemas (Pydantic)** ✅
- [schemas/reading.py](backend/app/schemas/reading.py):
  - `ReadingBase`: Shared fields
  - `ReadingCreate`: Input validation (includes sensor_id)
  - `ReadingRead`: API response (includes id, from_attributes=True for ORM mapping)
  - Uses field aliases for CSV compatibility (e.g., `0.3_um_count` → `pm0_3_um_count`)

### 4. **Reading API Endpoints** ✅
- [api/v1/readings.py](backend/app/api/v1/readings.py):
  - `POST /api/v1/readings` — Create single reading
  - `POST /api/v1/readings/bulk` — Bulk create (optimized for CSV ingestion)
  - `GET /api/v1/readings/sensor/{sensor_id}?start_time=...&end_time=...` — Time-range queries

### 5. **CSV Ingestion Service** ✅
- [services/ingestion.py](backend/app/services/ingestion.py):
  - `parse_purpleair_csv()`: Parses PurpleAir CSV exports
    - Maps `sensor_index` (int) → `sensor_id` (UUID)
    - Converts Unix timestamps to datetime
    - Handles missing values gracefully
  - Returns `List[ReadingCreate]` for bulk insert

### 6. **CLI Loader Utility** ✅
- [load_csv.py](backend/load_csv.py): One-command data loading:
  - Connects to DB, creates tables if needed
  - Loads all sensors from DB to build mapping
  - Parses CSV and bulk-inserts readings in batches
  - **Usage**: `python load_csv.py --csv /path/to/sensor_data_2020_hourly.csv`

### 7. **Updated FastAPI App** ✅
- [main.py](backend/app/main.py): Registered readings router
- [dependencies.py](backend/app/dependencies.py): Added `get_reading_repository()` dependency

---

## Quick Start

### 1. Start Infrastructure
```bash
cd infra
docker compose up -d
cd ../backend
uvicorn app.main:app --reload
```

### 2. Create Sample Sensors (via API or DB)
```bash
POST http://localhost:8000/api/v1/sensors
{
  "provider": "PurpleAir",
  "provider_sensor_id": 72171,
  "name": "Downtown LA",
  "lat": 34.052,
  "lon": -118.243,
  "is_active": true
}
```

### 3. Load CSV Data
```bash
python load_csv.py --csv ../raw_pull_example/sensor_data_2020_hourly.csv
```

### 4. Query Readings
```bash
GET http://localhost:8000/api/v1/readings/sensor/{sensor_id}?start_time=2024-01-01T00:00:00Z&end_time=2024-01-31T23:59:59Z
```

---

## Architecture Decisions

| Decision | Why |
|----------|-----|
| Async bulk insert via `create_bulk()` | Handles 100k+ records efficiently |
| CSV parsing in service layer | Decouples ingestion logic from API/DB |
| `provider_sensor_id` mapping | Matches PurpleAir API field names exactly |
| Nullable weather/PM fields | Sensors may not have all readings at once |
| Indexed (sensor_id, timestamp) | Fast time-range queries without full table scans |

---

## Data Flow

```
PurpleAir CSV
    ↓
parse_purpleair_csv()
    ↓
Sensor mapping (provider_sensor_id → UUID)
    ↓
List[ReadingCreate] (validated Pydantic)
    ↓
create_bulk() via ReadingRepository
    ↓
PostgreSQL (readings table)
    ↓
API Query: GET /readings/sensor/{id}?start_time=...&end_time=...
```

---

## Files Added/Modified

### New Files
- `backend/app/api/v1/readings.py` — Reading endpoints
- `backend/app/services/ingestion.py` — CSV parsing
- `backend/load_csv.py` — CLI loader
- `INGESTION_GUIDE.md` — Detailed usage guide

### Modified Files
- `backend/app/models/reading.py` — Already existed, now integrated
- `backend/app/repositories/reading.py` — Already existed, now integrated
- `backend/app/schemas/reading.py` — Already existed, now integrated
- `backend/app/dependencies.py` — Added `get_reading_repository()`
- `backend/app/main.py` — Added readings router
- `.github/copilot-instructions.md` — Updated with new components

---

## Next Steps

1. **Validation & Error Handling** — Add retry logic for failed bulk inserts
2. **Scheduled Ingestion** — Celery workers to auto-pull from PurpleAir API
3. **AQI Calculation** — Compute health indices (EPA AQI, etc.)
4. **Data Deduplication** — Prevent duplicate readings if re-running ingestion
5. **Alembic Migrations** — Version control for schema changes
6. **Mobile/Web Frontends** — Consume `/api/v1/readings` endpoint

---

## Testing the Pipeline

### End-to-End Test
```bash
# 1. Start services
cd infra && docker compose up -d && cd ../backend

# 2. Check health
curl http://localhost:8000/health

# 3. Create test sensor
curl -X POST http://localhost:8000/api/v1/sensors \
  -H "Content-Type: application/json" \
  -d '{"provider":"Test","provider_sensor_id":99999,"lat":0,"lon":0}'

# 4. Load CSV (make sure provider_sensor_id in CSV matches above)
python load_csv.py --csv ../raw_pull_example/sensor_data_2020_hourly.csv

# 5. Query readings
curl "http://localhost:8000/api/v1/readings/sensor/{sensor_id}?start_time=2020-01-01T00:00:00Z&end_time=2020-12-31T23:59:59Z"
```

---

## Common Issues

**"No readings to insert"**
→ Check that CSV `sensor_index` values exist in DB as `provider_sensor_id`

**"sensor_mapping is required"**
→ No sensors found in DB. Create sensors first via API or manually.

**"Missing required columns: sensor_index, time_stamp"**
→ CSV format mismatch. Ensure column names exactly match PurpleAir export format.

**Memory issues with large files**
→ Use `--batch-size 100` to insert in smaller chunks

---

## Documentation

- **Usage Guide**: See [INGESTION_GUIDE.md](INGESTION_GUIDE.md)
- **AI Agent Guide**: See [.github/copilot-instructions.md](.github/copilot-instructions.md)
- **Architecture**: See [docs/architecture.md](docs/architecture.md) (to be expanded)
