# 🌍 Air Pollution Monitoring Platform

## Project Overview
A **cross-platform air pollution monitoring system** designed for both **public users** and **researchers**.

**What it does:**
- Polls real-time air quality data from PurpleAir sensors (every 5 minutes)
- Stores 30 days of historical data for analysis
- Exposes REST API for mobile/web clients
- Will display sensors on an interactive map with GPS integration

**Target users:**
- **Public**: View air quality on a map, check local sensor readings
- **Researchers**: Manage sensor groups, analyze historical data, tune parameters

---

## Current Status: Backend Development Phase

### ✅ Implemented
- FastAPI async REST API with versioned endpoints (`/api/v1/*`)
- PostgreSQL database with async SQLAlchemy ORM
- PurpleAir Groups API integration (polls all sensors in one request)
- Celery background worker for scheduled polling
- Repository pattern for data access
- Pydantic schemas for API contracts
- CORS middleware for web/mobile clients
- Connection pooling for concurrent users (10 base + 20 overflow)
- Standardized error handling (`core/exceptions.py`)
- 30-day data retention with auto-cleanup
- Database indexes for optimized time-range queries
- Configurable parameters via `.env` file

### 🚧 Next Up
- Redis caching layer
- AQI calculation service
- Pagination for list endpoints

### 📋 Future
- Authentication (Google login for users, researcher codes)
- Flutter mobile app with map UI
- Path-finding with air quality constraints

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| API | Python 3.11, FastAPI, Pydantic |
| Database | PostgreSQL 16 (async via asyncpg) |
| ORM | SQLAlchemy 2.0 (async) |
| Task Queue | Celery + Redis |
| Caching | Redis 7 |
| Mobile | Flutter (iOS, Android, Web) |
| Infrastructure | Docker Compose |

---

## Quick Start (Development)

### Prerequisites
- Python 3.11+
- Docker & Docker Compose
- (Optional) Flutter SDK for mobile development

### 1. Start Infrastructure
```bash
cd infra
docker compose up -d
```
This starts:
- PostgreSQL on port `5433`
- Redis on port `6379`

### 2. Configure Environment
```bash
cd backend
cp .env.example .env
# Edit .env with your PurpleAir API key and group ID
```

Required in `.env`:
```env
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db
PURPLEAIR_API_KEY=your-api-key-here
PURPLEAIR_GROUP_ID=your-group-id-here
```

### 3. Install Python Dependencies
```bash
cd backend
pip install -r requirements.txt
```

### 4. Start the API Server
```bash
cd backend
uvicorn app.main:app --reload
```
- API available at: http://localhost:8000
- Swagger docs at: http://localhost:8000/docs

### 5. Start Background Polling (Optional)
```bash
# Terminal 2: Celery worker
cd backend
celery -A app.workers.celery_app worker --loglevel=info

# Terminal 3: Celery beat (scheduler)
celery -A app.workers.celery_app beat --loglevel=info
```

---

## Project Structure

```
App/
├── backend/
│   ├── app/
│   │   ├── api/v1/              # REST endpoints
│   │   │   ├── sensors.py       # Sensor CRUD
│   │   │   ├── readings.py      # Reading queries
│   │   │   └── admin.py         # Sensor group management
│   │   ├── core/
│   │   │   ├── config.py        # Environment settings (.env)
│   │   │   ├── database.py      # Async engine + connection pool
│   │   │   ├── exceptions.py    # Standardized error handling
│   │   │   └── purpleair_config.py  # Polling parameters
│   │   ├── models/              # SQLAlchemy ORM models
│   │   ├── repositories/        # Database access layer
│   │   ├── schemas/             # Pydantic request/response models
│   │   ├── services/            # Business logic (AQI, ingestion)
│   │   ├── workers/             # Celery tasks (polling)
│   │   └── main.py              # FastAPI app entry point
│   ├── .env                     # Local environment (git-ignored)
│   ├── .env.example             # Template for .env
│   └── requirements.txt
├── infra/
│   └── docker-compose.yml       # PostgreSQL + Redis
├── mobile/                      # Flutter app (placeholder)
├── docs/                        # Additional documentation
└── .github/
    └── copilot-instructions.md  # AI assistant guidelines
```

---

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| GET | `/api/v1/sensors` | List all sensors |
| GET | `/api/v1/sensors/{id}` | Get sensor by ID |
| POST | `/api/v1/sensors` | Create sensor |
| GET | `/api/v1/readings/sensor/{id}` | Get readings for sensor (time range) |
| POST | `/api/v1/readings` | Create single reading |
| POST | `/api/v1/readings/bulk` | Bulk create readings |
| POST | `/api/v1/admin/monitor-sensor` | Add sensor to monitoring group |
| DELETE | `/api/v1/admin/monitor-sensor/{id}` | Remove from monitoring |
| GET | `/api/v1/admin/monitored-sensors` | List monitored sensors |

Full API docs: http://localhost:8000/docs

---

## Configuration

### Environment Variables (`.env`)
| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `DATABASE_URL` | Yes | - | PostgreSQL connection string |
| `PURPLEAIR_API_KEY` | Yes | - | Your PurpleAir API key |
| `PURPLEAIR_GROUP_ID` | Yes | - | Your PurpleAir group ID |
| `REDIS_URL` | No | `redis://localhost:6379/0` | Redis connection |
| `DB_POOL_SIZE` | No | `10` | Database connection pool size |
| `DB_MAX_OVERFLOW` | No | `20` | Extra connections when busy |
| `CORS_ORIGINS` | No | localhost ports | Allowed web origins |

### PurpleAir Tuning (`purpleair_config.py`)
| Parameter | Default | Description |
|-----------|---------|-------------|
| `POLLING_INTERVAL` | 5 min | How often to fetch data |
| `DATA_RETENTION_DAYS` | 30 | Days of history to keep |
| `SELECTED_FIELDS` | PM2.5, temp, humidity, etc. | What data to pull |
| `AUTO_CLEANUP_ENABLED` | True | Auto-delete old readings |

---

## Database Models

### Sensor
Physical air quality sensor from PurpleAir.
- `id` (UUID) - Internal ID
- `provider_sensor_id` (int) - PurpleAir sensor_index
- `name`, `lat`, `lon` - Location info
- `is_active` (bool) - Currently reporting

### Reading
Time-series data from sensors.
- `sensor_id` (FK) - Links to Sensor
- `timestamp` - When reading was taken
- `pm1_0`, `pm2_5`, `pm10_0` - Particulate matter (μg/m³)
- `temperature_c`, `humidity`, `pressure` - Environmental
- Particle counts (0.3μm through 10μm)

### MonitoredSensor
Tracks which sensors we're actively polling.
- `sensor_index` - PurpleAir ID
- `name` - Human-readable label
- `is_active` - Currently monitoring

---

## Development Guidelines

1. **Async only** - All database operations use `AsyncSession`
2. **Repository pattern** - DB queries only in `repositories/*.py`
3. **Config from .env** - Never hardcode secrets
4. **PurpleAir pattern fixed** - Don't change polling logic without approval

For detailed AI coding guidelines, see `.github/copilot-instructions.md`.

---

## License
[TBD]
