# AI Copilot Instructions for Air Pollution Monitoring Platform

## Project Mission
Cross-platform air pollution monitoring system with real-time sensor data aggregation, APIs for data access, and future mobile/web frontends for visualization and pollution-aware routing.

## Architecture Overview

### Core Components
- **Backend (Python/FastAPI)**: Async REST API serving sensor data; lives in `backend/app/`
- **Database (PostgreSQL)**: Single source of truth; runs in Docker on port 5433
- **Mobile (Flutter)**: Early stage placeholder; located in `mobile/`
- **Infrastructure (Docker Compose)**: Local dev setup in `infra/`

### Data Flow Pattern
```
Sensors → PostgreSQL ← FastAPI Routes ← Repositories ← Schemas (Pydantic)
                           ↓
                      Flask Dependencies
```

## Critical Architecture Decisions

### 1. **Async-Only Database Access**
- **Rule**: All database operations MUST use SQLAlchemy async (`AsyncSession`)
- **Engine**: Single `create_async_engine()` in [core/database.py](backend/app/core/database.py) — this is the source of truth
- **Pattern**: Routes depend on `get_session()` FastAPI dependency → injects `AsyncSession` → passed to repository
- **Key Files**: 
  - [core/database.py](backend/app/core/database.py) — engine setup, `Base` declarative
  - [dependencies.py](backend/app/dependencies.py) — `get_sensor_repository()` dependency

### 2. **Repository Layer (Data Access Isolation)**
- All DB queries happen in repositories, never directly in route handlers
- Repositories receive `AsyncSession` via constructor and expose async methods
- Example: [repositories/sensor.py](backend/app/repositories/sensor.py) has `create()`, `get_by_id()`, `get_all()`, `update()`
- **Why**: Testability, reusability, clean separation of concerns

### 3. **Pydantic Schemas (API Contracts)**
- Three classes per entity: `Base` (shared fields), `Create` (input), `Read` (output)
- Use `from_attributes = True` in `Config` to map SQLAlchemy ORM models to Pydantic
- Example: [schemas/sensor.py](backend/app/schemas/sensor.py) uses `ge`/`le` validators for lat/lon bounds
- `provider_sensor_id` is string in schema (API contract) but integer in DB (maps to PurpleAir API `sensor_index`)

### 4. **SQLAlchemy ORM Patterns**
- Models inherit from `Base` defined in `core/database.py`
- Use `relationship()` for foreign keys (e.g., Sensor → Reading one-to-many)
- Example: [models/sensor.py](backend/app/models/sensor.py) has `readings = relationship(..., cascade="all, delete-orphan")`
- UUIDs use `sqlalchemy.dialects.postgresql.UUID` with `as_uuid=True`

### 5. **FastAPI Route Structure**
- Routes organized by resource version: `api/v1/sensors.py`
- Use `APIRouter` with `include_router()` in `main.py` (prefix + tags)
- Dependency injection via `Depends()` for repos, sessions, auth (future)
- Example: [api/v1/sensors.py](backend/app/api/v1/sensors.py) — GET all, GET by ID

## Development Workflow

### Start Infrastructure
```bash
cd infra
docker compose up -d          # PostgreSQL on :5433, Redis on :6379
cd ../backend
uvicorn app.main:app --reload  # API on :8000 with hot-reload
```

### Expected Startup
- On first run, `app.on_event("startup")` in [main.py](backend/app/main.py) creates all tables via `Base.metadata.create_all()`
- No Alembic migrations yet—table creation is automatic
- `GET /health` returns `{"status": "ok"}`

### Adding New Endpoints
1. Create Pydantic schema in `schemas/{entity}.py` (Base/Create/Read classes)
2. Create repository methods in `repositories/{entity}.py`
3. Add dependency in `dependencies.py` (e.g., `get_{entity}_repository()`)
4. Add routes in `api/v1/{entity}.py` with typed responses and error handling

## Project Constraints & Platform Notes

- **Windows Compatibility**: Port 5433 for PostgreSQL (avoids conflict with port 5432)
- **Environment Variables**: `DATABASE_URL` must be in `backend/.env`; parsed via [core/config.py](backend/app/core/config.py)
- **No Breaking Changes**: Preserve existing repository interfaces and async patterns
- **Testability First**: Repositories are pure (no side effects beyond DB commits) — easy to unit test with mock sessions

## Planned Next Steps (Short Term)
1. ✅ Repository layer (sensor only)
2. ✅ Pydantic schemas (sensor only)
3. ✅ CRUD endpoints for readings
4. ✅ Readings repository + schema
5. ✅ Data ingestion service (CSV parsing & bulk insert)
6. ✅ Readings API endpoints (GET by sensor, date range; POST single/bulk)
7. ⬜ Validation and error handling layer (expand error codes)
8. ⬜ Basic auth endpoints
9. ⬜ Alembic migrations
10. ⬜ Celery workers for scheduled ingestion
11. ⬜ AQI calculation service

## Common Pitfalls to Avoid
- **Don't**: Call `session.commit()` inside repositories without handling exceptions
- **Don't**: Import models directly in route handlers—always go through repositories
- **Don't**: Assume frontend exists—plan APIs to be self-documenting with examples
- **Don't**: Add synchronous DB calls—async is mandatory
- **Don't**: Mix Pydantic schema validation with repository logic

## Key Files Reference
| File | Purpose |
|------|---------|
| [backend/app/main.py](backend/app/main.py) | FastAPI app entry point, router registration, startup |
| [backend/app/core/config.py](backend/app/core/config.py) | Environment settings loading |
| [backend/app/core/database.py](backend/app/core/database.py) | SQLAlchemy async engine, Base, session factory |
| [backend/app/models/sensor.py](backend/app/models/sensor.py) | Sensor ORM model with relationships |
| [backend/app/models/reading.py](backend/app/models/reading.py) | Reading ORM model (time-series data) |
| [backend/app/repositories/sensor.py](backend/app/repositories/sensor.py) | Sensor data access (CRUD) |
| [backend/app/repositories/reading.py](backend/app/repositories/reading.py) | Reading data access (CRUD, bulk insert, time-range queries) |
| [backend/app/schemas/sensor.py](backend/app/schemas/sensor.py) | Sensor Pydantic schemas (API contracts) |
| [backend/app/schemas/reading.py](backend/app/schemas/reading.py) | Reading Pydantic schemas (with particle count fields) |
| [backend/app/api/v1/sensors.py](backend/app/api/v1/sensors.py) | Sensor endpoints (GET all, GET by ID) |
| [backend/app/api/v1/readings.py](backend/app/api/v1/readings.py) | Reading endpoints (GET by sensor/date, POST single/bulk) |
| [backend/app/dependencies.py](backend/app/dependencies.py) | FastAPI dependency providers |
| [backend/app/services/ingestion.py](backend/app/services/ingestion.py) | CSV parsing and data transformation for ingestion |
| [backend/load_csv.py](backend/load_csv.py) | CLI utility for bulk-loading PurpleAir CSV data |
| [infra/docker-compose.yml](infra/docker-compose.yml) | Docker services (PostgreSQL, Redis) |

## Future Integration Points
- **Celery Workers** ([workers/celery_app.py](backend/app/workers/celery_app.py)) — for async ingestion tasks
- **AQI Service** ([services/aqi.py](backend/app/services/aqi.py)) — calculation logic, not yet implemented
- **Ingestion Service** ([services/ingestion.py](backend/app/services/ingestion.py)) — data pipeline, not yet implemented
- **Mobile App** ([mobile/](mobile/)) — Flutter starter; will call backend API
- **Authentication** ([core/security.py](backend/app/core/security.py)) — stub, not yet implemented
