# AI Copilot Instructions for Air Pollution Monitoring Platform

## Project Mission
Cross-platform air pollution monitoring system: real-time PurpleAir sensor polling -> PostgreSQL -> FastAPI -> Flutter mobile/web clients. Designed for researchers and public users.

---

## Architecture Overview

### Data Flow (Current Implementation)
```
PurpleAir Groups API -> Celery Worker (polls every 5 min) -> PostgreSQL
                                                                 |
Flutter Apps (future) <- FastAPI (/api/v1/*) <- Repositories <- Pydantic Schemas
```

### Key Components
| Component | Location | Tech |
|-----------|----------|------|
| Backend API | `backend/app/` | FastAPI, async SQLAlchemy |
| Polling Worker | `backend/app/workers/purpleair_poller.py` | Celery + httpx |
| Config (ALL params) | `backend/app/core/purpleair_config.py` | Single source of truth |
| Database | Docker, port **5433** | PostgreSQL 16 |
| Task Queue | Docker, port 6379 | Redis 7 |
| Mobile | `mobile/` | Flutter (placeholder) |

---

## Critical Rules

### 1. PurpleAir API Integration (DO NOT CHANGE PATTERN)
- **Groups API only**: One request fetches all sensors (500ms rate limit)
- All config in [purpleair_config.py](backend/app/core/purpleair_config.py) - API key, group ID, polling interval, fields
- Poller converts `sensor_index` (PurpleAir) -> `sensor_id` (UUID) via Sensor table lookup
- Temperature F->C conversion happens in `_parse_purpleair_response()`

### 2. Async-Only Database Access
- All DB ops use `AsyncSession` from `core/database.py`
- Pattern: Route -> Depends(get_session) -> Repository -> Model
- Never call sync SQLAlchemy methods

### 3. Repository Pattern (Mandatory)
- DB queries **only** in `repositories/*.py`, never in routes
- Repos get `AsyncSession` via constructor, expose async methods
- Example: `SensorRepository.get_by_provider_sensor_id()` for poller lookups

### 4. Pydantic Schema Convention
```python
class {Entity}Base(BaseModel): ...    # Shared fields
class {Entity}Create({Entity}Base): ... # Input (POST body)
class {Entity}Read({Entity}Base): ...   # Output (response)
```
Use `from_attributes = True` for ORM mapping.

---

## Development Workflow

### Start All Services (3 terminals)
```bash
# Terminal 1: Infrastructure
cd infra && docker compose up -d  # PostgreSQL :5433, Redis :6379

# Terminal 2: API Server
cd backend && uvicorn app.main:app --reload  # :8000

# Terminal 3: Celery (for polling)
cd backend && celery -A app.workers.celery_app worker --loglevel=info
# Optional: Add beat for scheduled polling
celery -A app.workers.celery_app beat --loglevel=info
```

### Environment Variables
`backend/.env` must contain (see `.env.example` for template):
```env
# Required
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db
PURPLEAIR_API_KEY=your-api-key-here
PURPLEAIR_GROUP_ID=your-group-id-here

# Optional (with defaults)
REDIS_URL=redis://localhost:6379/0
CACHE_TTL_SECONDS=300
DB_POOL_SIZE=10
DB_MAX_OVERFLOW=20
```

---

## Configuration Architecture

### Two Config Files (Intentional Separation)
| File | Purpose | Contains |
|------|---------|----------|
| `core/config.py` | Environment settings | DB URL, Redis, CORS, pool sizes |
| `core/purpleair_config.py` | PurpleAir tuning | Polling interval, fields, retention |

**Why separate?** 
- `config.py` = infrastructure (changes per environment)
- `purpleair_config.py` = domain logic (researchers tune this)

### Data Retention: 30 Days
- Readings older than 30 days are auto-deleted
- Enables historical analysis (avg by time of day, weekly trends)
- Configurable via `DATA_RETENTION_DAYS` in `purpleair_config.py`

---

## Key Files Reference

| File | Purpose |
|------|---------|
| [core/purpleair_config.py](backend/app/core/purpleair_config.py) | **ALL PurpleAir params** - API key, group ID, fields, intervals, AQI algorithm |
| [workers/purpleair_poller.py](backend/app/workers/purpleair_poller.py) | Groups API polling logic, bulk insert, AQI calculation, auto-cleanup |
| [workers/celery_app.py](backend/app/workers/celery_app.py) | Task scheduler config |
| [api/v1/admin.py](backend/app/api/v1/admin.py) | Add/remove monitored sensors dynamically |
| [api/v1/health.py](backend/app/api/v1/health.py) | Health checks and cache status endpoints |
| [models/monitored_sensor.py](backend/app/models/monitored_sensor.py) | Tracks which sensors to poll |
| [repositories/sensor.py](backend/app/repositories/sensor.py) | `get_by_provider_sensor_id()` for sensor_index->UUID |
| [repositories/reading.py](backend/app/repositories/reading.py) | Readings with pagination, latest readings for map |
| [services/aqi.py](backend/app/services/aqi.py) | AQI calculation (US EPA + EU algorithms) |
| [services/ingestion.py](backend/app/services/ingestion.py) | CSV parsing for bulk historical data |
| [core/cache.py](backend/app/core/cache.py) | Redis cache with graceful degradation |

---

## Adding New Features

### New API Endpoint
1. Schema: `schemas/{entity}.py` (Base/Create/Read)
2. Repository: `repositories/{entity}.py` (CRUD methods)
3. Dependency: `dependencies.py` (get_{entity}_repository)
4. Route: `api/v1/{entity}.py` (use APIRouter)
5. Register: `main.py` (include_router)

### New Configurable Parameter
Add to `core/purpleair_config.py` with:
- Clear comment explaining what/why/how
- Sensible default
- Import where needed

---

## Common Pitfalls
- Do NOT modify API call patterns in `purpleair_poller.py` without approval
- Do NOT add sync DB calls - async only
- Do NOT hardcode API keys - use `purpleair_config.py`
- Do NOT query DB in route handlers - use repositories
- DO use bulk insert for readings (`create_bulk()`)
- DO respect `DATA_RETENTION_DAYS` for cleanup

---

## TODO: Implementation Roadmap

### Phase 1: Configuration & Environment ✅ COMPLETED
- [x] **Centralize ALL config**: `core/config.py` with Pydantic Settings + `.env` support
- [x] **Add CORS configuration**: Middleware in `main.py`, origins configurable
- [x] **Standardized error handling**: `core/exceptions.py` with consistent JSON errors
- [x] **Database connection pooling**: 10 base + 20 overflow connections
- [x] **Database indexes**: Composite index on `(sensor_id, timestamp)` for fast queries
- [x] **30-day data retention**: Historical analysis enabled
- [x] **Environment template**: `.env.example` with all variables documented

### Phase 2: AQI, Caching & Performance ✅ COMPLETED
- [x] **AQI calculation service**: US EPA (default) + EU algorithms in `services/aqi.py`
- [x] **AQI stored in readings**: `aqi_value`, `aqi_category`, `aqi_color` columns
- [x] **AQI calculated on poll**: Poller calculates AQI when inserting readings
- [x] **AQI config**: `AQI_ALGORITHM` setting in `purpleair_config.py`
- [x] **Redis caching layer**: `core/cache.py` with graceful degradation
- [x] **Cache status endpoint**: `/api/v1/status` shows cache health
- [x] **Pagination**: limit/offset on readings (default: 100, max: 1000)
- [x] **Latest readings endpoint**: `/api/v1/readings/latest` for map display

### Phase 3: Authentication & Multi-User Support (NEXT)
- [ ] **Session-based auth**: Google login for public users
- [ ] **Researcher authentication**: Lab codes for elevated access
- [ ] **Role-based access**: Researchers can modify sensor groups

### Phase 4: Flutter Mobile App (LATER)
- [ ] **Map UI**: Display sensors with real-time data
- [ ] **GPS integration**: Show user location
- [ ] **Sensor details**: Click to view readings

### Phase 5: Production Deployment (LATER)
- [ ] **Alembic migrations**: Replace `create_all()` for production safety
- [ ] **Docker production config**: Separate compose file
- [ ] **SSL/HTTPS**: Secure connections
