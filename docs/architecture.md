# Architecture Overview

## System Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              EXTERNAL                                       │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│   ┌─────────────────┐                              ┌──────────────────┐    │
│   │  PurpleAir API  │                              │  Flutter App     │    │
│   │  (Data Source)  │                              │  (Mobile/Web)    │    │
│   └────────┬────────┘                              └────────┬─────────┘    │
│            │                                                │              │
│            │ Polls every 5 min                              │ HTTP/REST    │
│            ▼                                                ▼              │
├─────────────────────────────────────────────────────────────────────────────┤
│                              BACKEND                                        │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│   ┌─────────────────┐         ┌─────────────────────────────────────┐      │
│   │  Celery Worker  │         │         FastAPI Application         │      │
│   │  (Background)   │         │                                     │      │
│   │                 │         │  ┌─────────────────────────────┐   │      │
│   │  ┌───────────┐  │         │  │      API Routes (v1/)       │   │      │
│   │  │  Poller   │  │         │  │  /sensors, /readings, /admin│   │      │
│   │  │  Task     │  │         │  └──────────────┬──────────────┘   │      │
│   │  └─────┬─────┘  │         │                 │                   │      │
│   │        │        │         │  ┌──────────────▼──────────────┐   │      │
│   └────────┼────────┘         │  │       Repositories          │   │      │
│            │                  │  │  (Data Access Layer)        │   │      │
│            │                  │  └──────────────┬──────────────┘   │      │
│            │                  │                 │                   │      │
│            │                  └─────────────────┼───────────────────┘      │
│            │                                    │                          │
│            │                  ┌─────────────────▼───────────────────┐      │
│            │                  │        SQLAlchemy Async             │      │
│            └──────────────────┤        (Connection Pool)            │      │
│                               │        10 + 20 overflow             │      │
│                               └─────────────────┬───────────────────┘      │
│                                                 │                          │
├─────────────────────────────────────────────────┼──────────────────────────┤
│                           INFRASTRUCTURE        │                          │
├─────────────────────────────────────────────────┼──────────────────────────┤
│                                                 │                          │
│   ┌─────────────────┐         ┌─────────────────▼───────────────────┐      │
│   │      Redis      │         │           PostgreSQL 16             │      │
│   │    (Port 6379)  │         │           (Port 5433)               │      │
│   │                 │         │                                     │      │
│   │  - Task Queue   │         │  Tables:                            │      │
│   │  - Caching      │         │  - sensors                          │      │
│   │    (future)     │         │  - readings (indexed)               │      │
│   │                 │         │  - monitored_sensors                │      │
│   └─────────────────┘         └─────────────────────────────────────┘      │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## Data Flow

### 1. Polling Flow (Background)
```
Celery Beat (scheduler)
    │
    │ Every 5 minutes
    ▼
Celery Worker
    │
    │ poll_purpleair task
    ▼
PurpleAirPoller._fetch_group_members()
    │
    │ GET /v1/groups/{group_id}/members
    ▼
PurpleAir API
    │
    │ Returns all sensor data
    ▼
PurpleAirPoller._parse_purpleair_response()
    │
    │ Convert F→C, map fields
    ▼
ReadingRepository.create_bulk()
    │
    │ Bulk INSERT
    ▼
PostgreSQL (readings table)
    │
    │ Auto-cleanup readings > 30 days
    ▼
Done
```

### 2. API Request Flow
```
Flutter App
    │
    │ GET /api/v1/readings/sensor/{id}?start_time=...&end_time=...
    ▼
FastAPI (main.py)
    │
    │ CORS middleware check
    ▼
Route Handler (readings.py)
    │
    │ Depends(get_reading_repository)
    ▼
ReadingRepository.get_for_sensor()
    │
    │ Uses composite index (sensor_id, timestamp)
    ▼
PostgreSQL
    │
    │ Fast query with index
    ▼
Pydantic Schema (ReadingRead)
    │
    │ Serialize to JSON
    ▼
HTTP Response
```

---

## Configuration Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                         .env file                               │
│  (Secrets - never committed to git)                             │
│                                                                 │
│  DATABASE_URL=postgresql+asyncpg://...                          │
│  PURPLEAIR_API_KEY=xxx                                          │
│  PURPLEAIR_GROUP_ID=123                                         │
│  REDIS_URL=redis://...                                          │
│  DB_POOL_SIZE=10                                                │
└───────────────────────────┬─────────────────────────────────────┘
                            │
            ┌───────────────┴───────────────┐
            ▼                               ▼
┌───────────────────────┐     ┌───────────────────────────────────┐
│   core/config.py      │     │   core/purpleair_config.py       │
│   (Infrastructure)    │     │   (Domain Logic)                 │
│                       │     │                                   │
│   • database_url      │     │   • POLLING_INTERVAL (5 min)     │
│   • redis_url         │     │   • DATA_RETENTION_DAYS (30)     │
│   • db_pool_size      │     │   • SELECTED_FIELDS              │
│   • cors_origins      │     │   • AUTO_CLEANUP_ENABLED         │
│   • environment       │     │   • API key (from .env)          │
└───────────────────────┘     └───────────────────────────────────┘

WHY SEPARATE?
• config.py = Changes between dev/staging/prod
• purpleair_config.py = Researchers tune these parameters
```

---

## Database Schema

### sensors
| Column | Type | Description |
|--------|------|-------------|
| id | UUID | Primary key |
| provider | VARCHAR | Always "PurpleAir" |
| provider_sensor_id | INTEGER | PurpleAir sensor_index (unique, indexed) |
| name | VARCHAR | Human-readable name |
| lat | FLOAT | Latitude |
| lon | FLOAT | Longitude |
| is_active | BOOLEAN | Currently reporting |

### readings
| Column | Type | Description |
|--------|------|-------------|
| id | UUID | Primary key |
| sensor_id | UUID | FK → sensors.id (indexed) |
| timestamp | TIMESTAMP | When reading was taken (indexed) |
| pm1_0, pm2_5, pm10_0 | FLOAT | Particulate matter μg/m³ |
| temperature_c | FLOAT | Celsius |
| humidity | FLOAT | % |
| pressure | FLOAT | millibars |
| um_0_3_count ... um_10_0_count | FLOAT | Particle counts |

**Indexes:**
- `ix_readings_sensor_timestamp` (sensor_id, timestamp) - For time-range queries
- `ix_readings_timestamp_hour` (timestamp) - For aggregations

### monitored_sensors
| Column | Type | Description |
|--------|------|-------------|
| id | UUID | Primary key |
| sensor_index | INTEGER | PurpleAir sensor_index (unique) |
| name | VARCHAR | Human-readable label |
| is_active | BOOLEAN | Currently polling |
| created_at | TIMESTAMP | When added |
| last_polled_at | TIMESTAMP | Last successful poll |
| last_error | VARCHAR | Error message if failed |

---

## Error Handling

All errors follow consistent JSON structure:

```json
{
    "error": {
        "code": "SENSOR_NOT_FOUND",
        "message": "Sensor with ID 'abc123' not found",
        "details": {
            "sensor_id": "abc123"
        }
    }
}
```

**Error Classes** (in `core/exceptions.py`):
- `SensorNotFoundError` (404)
- `ReadingNotFoundError` (404)
- `InvalidTimeRangeError` (400)
- `SensorAlreadyMonitoredError` (409)
- `PurpleAirAPIError` (503)

---

## Connection Pooling

```
┌─────────────────────────────────────────┐
│          Connection Pool                │
│                                         │
│   Base Pool: 10 connections             │
│   ┌───┐ ┌───┐ ┌───┐ ... ┌───┐          │
│   │ 1 │ │ 2 │ │ 3 │     │10 │          │
│   └───┘ └───┘ └───┘     └───┘          │
│                                         │
│   Overflow: Up to 20 more when busy     │
│   ┌───┐ ┌───┐ ... ┌───┐                │
│   │11 │ │12 │     │30 │                │
│   └───┘ └───┘     └───┘                │
│                                         │
│   Max total: 30 concurrent connections  │
└─────────────────────────────────────────┘

Request comes in → Get connection from pool
Query executes (10-50ms)
Request done → Return connection to pool

Result: 30 connections can serve 500+ concurrent users
```

---

## File Organization

```
backend/app/
├── api/v1/              # HTTP endpoints
│   ├── sensors.py       # GET/POST /sensors
│   ├── readings.py      # GET/POST /readings
│   └── admin.py         # Sensor management
│
├── core/                # Configuration & infrastructure
│   ├── config.py        # Environment settings
│   ├── database.py      # SQLAlchemy engine + pool
│   ├── exceptions.py    # Error handling
│   └── purpleair_config.py  # Polling parameters
│
├── models/              # SQLAlchemy ORM
│   ├── sensor.py
│   ├── reading.py
│   └── monitored_sensor.py
│
├── repositories/        # Data access layer
│   ├── sensor.py        # SensorRepository
│   └── reading.py       # ReadingRepository
│
├── schemas/             # Pydantic models
│   ├── sensor.py        # SensorCreate, SensorRead
│   ├── reading.py       # ReadingCreate, ReadingRead
│   └── monitored_sensor.py
│
├── services/            # Business logic
│   ├── aqi.py           # AQI calculation (TODO)
│   └── ingestion.py     # CSV import
│
├── workers/             # Background tasks
│   ├── celery_app.py    # Celery config
│   └── purpleair_poller.py  # Polling logic
│
├── dependencies.py      # FastAPI Depends()
└── main.py              # App entry point
```
