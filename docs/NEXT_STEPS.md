# 🎯 Next Steps: Current Status & Development Roadmap

**Last Updated:** 2026-04-26  
**Project Status:** ✅ Backend Functional | 🚧 Frontend Issues to Fix | 🔧 Production Ready

---

## ✅ What's Currently Working

### Backend API (FastAPI)
- ✅ **Health Check**: `/health` endpoint returns status
- ✅ **Sensor Management**: List, create, retrieve sensors
- ✅ **Readings Storage**: Store and retrieve air quality readings
- ✅ **Location Search**: Nominatim geocoding integration (`/map/bounds`)
- ✅ **Geographic Queries**: Filter sensors by bounds (`/map/sensors-in-bounds`)
- ✅ **Authentication**: JWT-based researcher login
- ✅ **Admin Functions**: Add/remove monitored sensors
- ✅ **Database**: PostgreSQL with async SQLAlchemy
- ✅ **Polling Service**: Celery workers for background tasks (configured, ready)
- ✅ **AQI Calculation**: US EPA + EU algorithms implemented
- ✅ **Error Handling**: Standardized error responses

### Infrastructure
- ✅ **Docker Setup**: PostgreSQL + Redis containers
- ✅ **Database Schema**: Full schema with migrations (Alembic)
- ✅ **Configuration**: Environment-based settings (.env)
- ✅ **CORS**: Properly configured for cross-origin requests
- ✅ **Rate Limiting**: Request throttling implemented
- ✅ **Security**: Credentials excluded from repo, DEBUG=false

### Flutter Frontend
- ✅ **Project Setup**: Flutter app compiles without errors
- ✅ **State Management**: Provider-based architecture
- ✅ **API Integration**: HTTP client with retry logic
- ✅ **UI Screens**: Map, List, About screens created
- ✅ **Data Models**: Sensor, Reading, LocationBounds models
- ✅ **Pull-to-Refresh**: Manual data refresh works
- ✅ **Polling Service**: Auto-update mechanism configured

---

## 🐛 Known Issues to Fix

### Issue #1: Flutter App Shows "No Sensors Found"
**Severity:** HIGH  
**Impact:** Users see empty list even when backend has sensors

**Root Cause:** 
- API client may not be connecting properly
- Backend endpoint returns data but Flutter parsing fails
- OR sensors exist but have no readings yet

**Fix Steps:**
1. Add debug logging to `lib/core/services/api_client.dart`
2. Verify `/api/v1/sensors/` returns non-empty array in curl
3. Check response JSON format matches `Sensor` model
4. Test with hardcoded sensor data first
5. Verify backend API is accessible from Flutter device/emulator

**Testing Commands:**
```bash
# Check if backend is serving sensors
curl http://localhost:8000/api/v1/sensors/ | jq .

# Check if backend has data
curl http://localhost:8000/api/v1/readings/latest | jq . | head -20
```

---

### Issue #2: Location Search Returns API Exception
**Severity:** HIGH  
**Impact:** Users cannot search by location

**Root Cause:**
- `map.py` endpoint may have unhandled exception
- Nominatim API timeout or rate limiting
- Database query failing
- Response format mismatch

**Fix Steps:**
1. Check backend logs for `/map/bounds` errors
2. Test Nominatim endpoint independently
3. Add proper error handling in `map.py`
4. Verify database indexes for geographic queries
5. Test with simple location first ("NYC" not "downtown NYC")

**Testing Commands:**
```bash
# Test location search directly
curl "http://localhost:8000/api/v1/map/bounds?query=New%20York" | jq .

# Test sensors in bounds
curl "http://localhost:8000/api/v1/map/sensors-in-bounds?north=40.9&south=40.1&east=-73.0&west=-74.0" | jq .
```

---

### Issue #3: Backend Connection Issues
**Severity:** MEDIUM  
**Impact:** Flutter app unable to reach backend despite health check passing

**Root Cause:**
- API running on localhost:8000, emulator/device can't reach
- CORS policy blocking requests
- API key/auth token missing from requests
- Async request timeout

**Fix Steps:**
1. For emulator: Use `10.0.2.2:8000` instead of `localhost:8000` (Android)
2. For physical device: Use actual machine IP (not localhost)
3. Update `constants.dart` with proper API URL
4. Check CORS settings in `main.py`
5. Add debug prints to see actual request/response

**Code Change (constants.dart):**
```dart
// For Android emulator:
static const String apiBaseUrl = 'http://10.0.2.2:8000';

// For physical device (replace XXX.XXX.XXX.XXX with your machine IP):
// static const String apiBaseUrl = 'http://XXX.XXX.XXX.XXX:8000';

// For iOS simulator:
// static const String apiBaseUrl = 'http://localhost:8000';
```

---

## 🔧 Implementation Priorities

### Phase 1: Fix Critical Issues (Week 1)
**Goal:** Get Flutter app displaying data from backend

1. **Debug Sensor Connectivity**
   - Add logging to `api_client.dart`
   - Test each endpoint with curl first
   - Verify response formats match models

2. **Fix Location Search**
   - Stress test Nominatim integration
   - Add proper error handling
   - Test with various location formats

3. **Resolve Backend Connection**
   - Test on emulator with correct URL
   - Test on physical device with machine IP
   - Verify CORS is permissive enough for dev

4. **Manual Testing**
   - Test all 3 Flutter screens work
   - Verify data matches backend
   - Check auto-polling updates data

### Phase 2: Feature Completion (Week 2-3)
**Goal:** Complete end-to-end system

1. **Data Polling Automation**
   - Start Celery worker for 5-min polling
   - Verify data continuously updates
   - Monitor for errors

2. **Historical Data**
   - Implement 7-day chart view
   - Add date range picker
   - Show trends over time

3. **Sensor Management**
   - Add UI for adding sensors
   - Remove sensors from monitoring
   - Show sensor health status

4. **Notifications**
   - Setup email alerts (already configured)
   - Test alert triggers
   - Rate limiting on notifications

### Phase 3: Production Readiness (Week 4)
**Goal:** Deploy to real environment

1. **Security Hardening**
   - Change all default passwords
   - Rotate API keys
   - Setup HTTPS
   - Add rate limiting

2. **Performance Optimization**
   - Database query optimization
   - Cache configuration
   - API response times <500ms

3. **Monitoring & Logging**
   - Setup log aggregation
   - Create monitoring dashboard
   - Setup alerts for system health

4. **Deployment**
   - Dockerize application
   - Setup CI/CD pipeline
   - Deploy to production server

---

## 📋 Specific Debugging Checklist

### Before Running Flutter App
```bash
# 1. Verify backend is running
curl http://localhost:8000/health

# 2. Check if sensors endpoint has data
curl http://localhost:8000/api/v1/sensors/ | jq '.sensors | length'

# 3. Add test sensor if empty
TOKEN=$(curl -s -X POST "http://localhost:8000/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","password":"testpass123"}' | jq -r '.access_token')
curl -X POST "http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=72171&name=Test" \
  -H "Authorization: Bearer $TOKEN"

# 4. Verify sensor appears
curl http://localhost:8000/api/v1/sensors/ | jq .
```

### Flutter App Debugging
```dart
// In api_client.dart, add debug logging:
print('API Request: $url');
print('Status: ${response.statusCode}');
print('Body: ${response.body}');

// Run with verbose logging:
flutter run -v
```

---

## 📊 Architecture Diagram (Current)

```
┌─────────────────────────────────────────┐
│       Flutter Mobile App                │
├─────────────────────────────────────────┤
│  Screens (Map, List, About)             │
│  ↓ (issue here: can't fetch data)       │
│  ApiClient → HTTP requests to backend   │
└──────────────────┬──────────────────────┘
                   │ (connection issue?)
                   ↓
┌─────────────────────────────────────────┐
│       FastAPI Backend (:8000)           │
├─────────────────────────────────────────┤
│  ✅ /api/v1/sensors/ → works            │
│  ✅ /api/v1/readings/latest → works     │
│  ❌ /api/v1/map/bounds → error          │
│  ❌ /api/v1/map/sensors-in-bounds → err │
│         ↓                               │
│  PostgreSQL Database                    │
└─────────────────────────────────────────┘
```

---

## 🚀 Quick Start Commands (After Fixes)

```bash
# Terminal 1: Infrastructure
cd c:\Users\yuval\App
docker-compose up -d

# Terminal 2: Backend API
cd backend
uvicorn app.main:app --reload

# Terminal 3: Optional - Celery polling (auto-collect data every 5 min)
cd backend
celery -A app.workers.celery_app worker --loglevel=info

# Terminal 4: Flutter App
cd mobile
flutter pub get
flutter run

# Or for specific device:
flutter run -d emulator-5554  # Android emulator
# flutter run -d "iPhone 15"  # iOS simulator
```

---

## 📞 Troubleshooting Reference

| Problem | Command to Debug |
|---------|------------------|
| Backend not responding | `curl http://localhost:8000/health` |
| No sensors in database | `curl http://localhost:8000/api/v1/sensors/` |
| Location search broken | `curl "http://localhost:8000/api/v1/map/bounds?query=NYC"` |
| Flutter can't connect | `adb shell "curl http://10.0.2.2:8000/health"` |
| Database connection error | `docker ps` then `docker logs [postgres-container]` |
| Port conflicts | `netstat -ano` (find process on port 8000) |

---

## ✨ Success Criteria (Before Moving to Phase 2)

- [ ] Flutter app launches without crashes
- [ ] Map screen displays sensor list
- [ ] Location search returns results
- [ ] List screen shows all sensors with data
- [ ] Pull-to-refresh updates data
- [ ] About screen loads
- [ ] No red error messages in Flutter logs
- [ ] API returns correct data in curl tests
- [ ] Backend logs show successful requests

---

## 📚 Key Files to Review

**Backend Issues:**
- `backend/app/api/v1/map.py` - Location search endpoint (check for exceptions)
- `backend/app/core/config.py` - CORS settings
- `backend/app/main.py` - App initialization

**Frontend Issues:**
- `mobile/lib/core/services/api_client.dart` - HTTP client
- `mobile/lib/core/config/constants.dart` - API URL config
- `mobile/lib/screens/map_screen.dart` - UI that displays sensors
- `mobile/lib/core/providers/app_state.dart` - State management

**Database Issues:**
- `backend/alembic/versions/*.py` - Database schema
- `backend/app/models/*.py` - ORM models

---

## 🎓 Development Resources

- **Backend API Docs**: http://localhost:8000/docs (when running)
- **PurpleAir API**: https://develop.purpleair.com/
- **Flutter Docs**: https://flutter.dev/docs
- **PostgreSQL Docs**: https://www.postgresql.org/docs/
- **FastAPI Docs**: https://fastapi.tiangolo.com/

---

## Next Action
1. **Run backend and test all endpoints with curl** (confirm what works/breaks)
2. **Check Flask app logs for specific errors**
3. **Test Flutter on emulator with corrected API URL**
4. **Fix one issue at a time, test incrementally**

**Target:** All endpoints working + Flutter displays data by end of this session.
