# Air Quality Monitor - Project Status

**Last Updated:** January 27, 2026  
**Phase:** Backend Development  
**Status:** Phase 2 Complete ✅

---

## Quick Start Checklist

To get the app running for development:

- [ ] **1. Prerequisites installed**
  - Python 3.11+
  - Docker & Docker Compose
  - Git

- [ ] **2. Infrastructure running**
  ```bash
  cd infra && docker compose up -d
  ```
  Verify: PostgreSQL on `:5433`, Redis on `:6379`

- [ ] **3. Environment configured**
  ```bash
  cd backend
  cp .env.example .env
  # Edit .env with your values
  ```

- [ ] **4. PurpleAir credentials set**
  Get from https://develop.purpleair.com/:
  - API key (READ key)
  - Group ID (create a group, add sensors)

- [ ] **5. Dependencies installed**
  ```bash
  cd backend
  pip install -r requirements.txt
  ```

- [ ] **6. API running**
  ```bash
  cd backend
  uvicorn app.main:app --reload
  ```
  Verify: http://localhost:8000/docs

- [ ] **7. (Optional) Background polling**
  ```bash
  # Second terminal
  cd backend
  celery -A app.workers.celery_app worker --loglevel=info
  
  # Third terminal (scheduler)
  celery -A app.workers.celery_app beat --loglevel=info
  ```

---

## What's Implemented

### ✅ Phase 1: Configuration & Infrastructure (COMPLETE)

| Component | File | Description |
|-----------|------|-------------|
| **Environment Config** | `core/config.py` | Database, Redis, CORS, pool settings from `.env` |
| **PurpleAir Config** | `core/purpleair_config.py` | API key, polling interval, retention (30 days) |
| **Database Pool** | `core/database.py` | 10 base + 20 overflow connections |
| **Error Handling** | `core/exceptions.py` | Standardized JSON error responses |
| **CORS Middleware** | `main.py` | Allows web/mobile clients |
| **DB Indexes** | `models/reading.py` | Composite index for fast time-range queries |
| **Env Template** | `.env.example` | Documented environment variables |

### ✅ Phase 2: AQI, Caching & Performance (COMPLETE)

| Component | File | Description |
|-----------|------|-------------|
| **AQI Service** | `services/aqi.py` | US EPA (default) + EU algorithms, pure functions |
| **AQI Config** | `core/purpleair_config.py` | `AQI_ALGORITHM` setting (US_EPA or EU) |
| **AQI in Readings** | `models/reading.py` | `aqi_value`, `aqi_category`, `aqi_color` columns |
| **Redis Cache** | `core/cache.py` | Async client with graceful degradation |
| **Cache Status** | `api/v1/health.py` | `/api/v1/status` + `/api/v1/cache/status` endpoints |
| **Pagination** | `repositories/reading.py` | limit/offset (default: 100, max: 1000) |
| **Latest Readings** | `api/v1/readings.py` | `/latest` endpoint for map display |

### ✅ Core Features (from earlier development)

| Feature | Status | Notes |
|---------|--------|-------|
| Sensor CRUD | ✅ | Create, read, list sensors |
| Reading CRUD | ✅ | Single + bulk insert |
| Time-range queries | ✅ | Get readings by sensor + date range |
| PurpleAir polling | ✅ | Groups API, all sensors in one request |
| Auto-cleanup | ✅ | Delete readings older than 30 days |
| Admin endpoints | ✅ | Add/remove monitored sensors |
| CSV ingestion | ✅ | Bulk import historical data |

---

## What's NOT Implemented Yet

### Phase 3: Authentication (NEXT)
- [ ] Google OAuth for public users
- [ ] Researcher lab codes
- [ ] Role-based permissions

### Phase 4: Flutter App
- [ ] Map widget with sensors
- [ ] GPS user location
- [ ] Sensor detail popups

### Phase 5: Production
- [ ] Alembic migrations
- [ ] Production Docker config
- [ ] SSL/HTTPS

---

## Architecture Summary

```
┌─────────────────┐      ┌─────────────────┐      ┌─────────────────┐
│  PurpleAir API  │      │  Flutter Apps   │      │   PostgreSQL    │
│  (external)     │      │  (future)       │      │   (port 5433)   │
└────────┬────────┘      └────────┬────────┘      └────────┬────────┘
         │                        │                        │
         │ Polls every 5 min      │ HTTP/REST              │
         ▼                        ▼                        │
┌─────────────────────────────────────────────────────────▼────────┐
│                        FastAPI Backend                           │
│                                                                  │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────────┐  │
│  │ Celery       │    │ API Routes   │    │ Repositories     │  │
│  │ (poller)     │    │ /api/v1/*    │    │ (data access)    │  │
│  └──────────────┘    └──────────────┘    └──────────────────┘  │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                   Connection Pool (10+20)                  │ │
│  └────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────┘
         │
         │ Task queue
         ▼
┌─────────────────┐
│      Redis      │
│   (port 6379)   │
└─────────────────┘
```

---

## Key Configuration

### Required Environment Variables
```env
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db
PURPLEAIR_API_KEY=your-api-key
PURPLEAIR_GROUP_ID=your-group-id
```

### Optional (with defaults)
```env
REDIS_URL=redis://localhost:6379/0
DB_POOL_SIZE=10
DB_MAX_OVERFLOW=20
CACHE_TTL_SECONDS=300
```

### Tunable Parameters (`purpleair_config.py`)
| Parameter | Default | Description |
|-----------|---------|-------------|
| `POLLING_INTERVAL` | 5 minutes | How often to fetch data |
| `DATA_RETENTION_DAYS` | 30 days | How long to keep readings |
| `AUTO_CLEANUP_ENABLED` | True | Auto-delete old data |
| `SELECTED_FIELDS` | PM, temp, humidity, etc. | What to pull from API |
| `AQI_ALGORITHM` | US_EPA | AQI formula (US_EPA or EU) |

---

## API Endpoints

### Health & Status
| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Basic health check (for load balancers) |
| GET | `/api/v1/status` | Detailed status (DB, cache, overall health) |
| GET | `/api/v1/cache/status` | Cache-only status for quick checks |

### Public Endpoints
| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/api/v1/sensors` | List sensors |
| GET | `/api/v1/sensors/{id}` | Get sensor |
| GET | `/api/v1/readings/sensor/{id}?start_time=...&end_time=...` | Readings by time range (paginated) |
| GET | `/api/v1/readings/sensor/{id}/latest` | Latest reading for a sensor |
| GET | `/api/v1/readings/latest` | Latest readings for ALL sensors (map display) |

### Admin Endpoints
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/v1/admin/monitor-sensor?sensor_index=...` | Add sensor to polling |
| DELETE | `/api/v1/admin/monitor-sensor/{sensor_index}` | Remove from polling |
| GET | `/api/v1/admin/monitored-sensors` | List monitored sensors |

Full documentation: http://localhost:8000/docs

---

## Files Reference

### Configuration
- `backend/.env` - Your local secrets (git-ignored)
- `backend/.env.example` - Template for `.env`
- `backend/app/core/config.py` - Loads `.env`, provides settings
- `backend/app/core/purpleair_config.py` - Polling parameters

### Core Code
- `backend/app/main.py` - FastAPI app entry point
- `backend/app/core/database.py` - SQLAlchemy engine + pool
- `backend/app/core/exceptions.py` - Error handling

### Documentation
- `README.md` - Project overview
- `docs/architecture.md` - Technical architecture
- `docs/roadmap.md` - Development plan
- `.github/copilot-instructions.md` - AI assistant guidelines
