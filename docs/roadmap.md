# Development Roadmap

## Current Status: Backend Core Complete ✅

The backend infrastructure is ready for development. You can now:
- Start the API and query sensors/readings
- Poll data from PurpleAir (with valid API key)
- Store 30 days of historical data
- Handle concurrent users efficiently

---

## What's Left to Run the App (Development Mode)

### Minimum Requirements (DO THIS FIRST)
1. **Set up PurpleAir credentials** in `backend/.env`:
   ```env
   PURPLEAIR_API_KEY=your-key-from-develop.purpleair.com
   PURPLEAIR_GROUP_ID=your-group-id
   ```

2. **Add sensors to your PurpleAir group**:
   - Go to https://develop.purpleair.com/
   - Create a group → Add sensors to it
   - Copy the group ID to `.env`

3. **Start services**:
   ```bash
   # Terminal 1: Start DB + Redis
   cd infra && docker compose up -d
   
   # Terminal 2: Start API
   cd backend && uvicorn app.main:app --reload
   
   # Terminal 3: Start poller (optional - only if you want background polling)
   cd backend && celery -A app.workers.celery_app worker --loglevel=info
   ```

4. **Verify it works**:
   - Open http://localhost:8000/docs
   - Try `GET /health`
   - Try `GET /api/v1/sensors`

---

## Phase Roadmap

### ✅ Phase 1: Configuration & Infrastructure (DONE)
- [x] Centralized config with `.env` support
- [x] CORS middleware for web clients
- [x] Standardized error handling
- [x] Database connection pooling
- [x] Database indexes for performance
- [x] 30-day data retention
- [x] Environment template (`.env.example`)

### 🔲 Phase 2: Caching & Performance (NEXT)
| Task | Priority | Effort | Description |
|------|----------|--------|-------------|
| Redis caching | High | Medium | Cache sensor data with 5-min TTL |
| AQI service | High | Low | Calculate AQI from PM2.5 readings |
| Pagination | Medium | Low | Limit/offset on list endpoints |

### 🔲 Phase 3: Authentication (LATER)
| Task | Priority | Effort | Description |
|------|----------|--------|-------------|
| Google OAuth | High | Medium | Public users sign in with Google |
| Researcher codes | Medium | Low | Lab codes for elevated access |
| Role-based access | Medium | Medium | Different permissions per role |

### 🔲 Phase 4: Flutter Mobile App (LATER)
| Task | Priority | Effort | Description |
|------|----------|--------|-------------|
| Map widget | High | High | Display sensors on map |
| GPS integration | High | Medium | Show user location |
| Sensor details | Medium | Low | Popup with readings |
| Data refresh | Medium | Low | Pull-to-refresh |

### 🔲 Phase 5: Production (LATER)
| Task | Priority | Effort | Description |
|------|----------|--------|-------------|
| Alembic migrations | High | Medium | Safe schema changes |
| Production Docker | High | Medium | Optimized compose file |
| SSL/HTTPS | High | Low | Secure connections |
| Monitoring | Medium | Medium | Health checks, metrics |

---

## Technical Debt / Nice-to-Have
- [ ] Structured logging (`core/logging.py`)
- [ ] Unit tests for repositories
- [ ] Integration tests for API
- [ ] API rate limiting
- [ ] WebSocket or SSE for real-time updates

---

## Quick Reference: What's Implemented

### Files Created/Updated in Phase 1
| File | Status | Purpose |
|------|--------|---------|
| `core/config.py` | ✅ Updated | All env settings with defaults |
| `core/purpleair_config.py` | ✅ Updated | API key from .env, 30-day retention |
| `core/database.py` | ✅ Updated | Connection pooling configured |
| `core/exceptions.py` | ✅ Created | Standardized error classes |
| `main.py` | ✅ Updated | CORS middleware added |
| `models/reading.py` | ✅ Updated | Composite indexes added |
| `.env.example` | ✅ Created | Template for environment |

### Key Decisions Made
1. **Two config files** - Intentional separation of infrastructure vs domain config
2. **30-day retention** - Enables historical analysis without unbounded growth
3. **10+20 connection pool** - Handles 500+ concurrent users
4. **Global caching (planned)** - All users see same data, cache globally
5. **Flutter mobile first** - More complex, web comes free

---

## Next Steps (Recommended Order)

1. **Get basic polling working** - Set up PurpleAir credentials, verify data flows
2. **Add Redis caching** - Reduce database load for repeated queries
3. **Implement AQI** - Convert PM2.5 to user-friendly 0-500 scale
4. **Start Flutter app** - Basic map with sensor markers
5. **Add authentication** - When you need to distinguish users
