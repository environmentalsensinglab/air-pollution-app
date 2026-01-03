# 🌍 Air Pollution Monitoring & Routing Platform

## Project Overview
This project is a **cross-platform air pollution monitoring system** designed for both **end users** and **researchers**.

The system aggregates data from distributed environmental sensors, exposes it through a clean API, and will later support:
- Real-time pollution visualization on maps
- Sensor exploration
- Pollution-aware routing (minimizing exposure)
- Research-grade querying and analytics

This repository currently contains the **backend API and infrastructure**.

---

## Tech Stack
### Backend
- Python 3.11
- FastAPI
- SQLAlchemy (async, 2.0 style)
- asyncpg
- Pydantic Settings

### Infrastructure
- Docker & Docker Compose
- PostgreSQL 16
- Redis 7

### Future (planned)
- Flutter mobile app
- Web frontend (TBD)
- GIS / routing algorithms
- ML-based pollution estimation

---

## Current Architecture

APP/
├── backend/
│ ├── app/
│ │ ├── core/
│ │ │ ├── config.py # Environment & settings
│ │ │ ├── logging.py # Not yet implemented
│ │ │ ├── security.py # Not yet implemented
│ │ │ └── database.py # Async DB engine & session
│ │ ├── models/
│ │ │ ├── reading.py # Not yet implemented
│ │ │ ├── user.py # Not yet implemented
│ │ │ └── sensor.py # SQLAlchemy ORM models
│ │ ├── api/ # (to be added) API routes - not yet implemented
│ │ │ ├── v1/ # (not yet implemented - all of the files)
│ │ │ | ├── auth.py
│ │ │ | ├── health.py
│ │ │ | ├── map.py
│ │ │ | └── sensors.py
│ │ ├── services/ # not yet implemented
│ │ | ├── aqi.py
│ │ | ├── ingestion.py
│ │ ├── workers/ # not yet implemented
│ │ | ├── celery_app.py
│ │ ├── schemas/ # (to be added) Pydantic models
│ │ ├── repositories/ # (to be added) DB access logic
│ │ ├── tests/ # not yet implemented
│ │ └── main.py # FastAPI app + lifecycle
│ └── .env # Local environment variables
│
├── infra/
│ ├── docker-compose.yml
│ └── postgres/
│ | └── init.sql
|
├── mobile/ # all the folders and files that came from flutter build
| └── pubspec.yaml #
│
└── README.md

---

## Database
- PostgreSQL runs in Docker
- Port `5433` is used on localhost to avoid Windows conflicts
- Database URL is provided via `.env`

Example:
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db


---

## Current Domain Model

### Sensor
Represents a physical air quality sensor.

Fields:
- `id` (UUID, primary key)
- `provider` (string)
- `provider_sensor_id` (string, unique)
- `name` (optional)
- `lat` (float)
- `lon` (float)
- `is_active` (boolean)

---

## Development Workflow

### Start infrastructure
```bash
cd infra
docker compose up -d

cd backend
uvicorn app.main:app --reload

CTRL + C
```

### Planned Next Steps (Short Term)
1. Add repository layer for database access
2. Add Pydantic schemas for API contracts
3. Implement CRUD endpoints for sensors
4. Add basic validation and error handling
5. (Optional) Add Alembic migrations

### Constraints & Design Decisions
1. Backend uses async-only DB access
2. SQLAlchemy engine is the single source of truth
3. No direct DB access inside route handlers
4. Repositories should be pure and testable
5. Environment variables must be respected
6. Windows + Docker compatibility is required

### AI Assistant Instructions (IMPORTANT)
If you are an AI assistant helping with this project:

1. Always respect the existing project structure
2. Prefer small, composable, reproducible code
3. Explain architectural decisions briefly before code
4. Use async SQLAlchemy patterns only
5. When suggesting future changes, add them as comments
6. Do NOT assume frontend implementation exists yet
7. Avoid breaking changes unless explicitly requested
8. Code should be easy to refactor later

The goal is clarity, correctness, and extensibility — not shortcuts.