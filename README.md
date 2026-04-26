# 🌍 Air Pollution Monitoring Platform

![Status](https://img.shields.io/badge/Status-Development-yellow)
![Backend](https://img.shields.io/badge/Backend-Functional-green)
![Frontend](https://img.shields.io/badge/Frontend-In%20Progress-orange)

A **cross-platform air quality monitoring system** that collects real-time air pollution data from PurpleAir sensors and makes it available through a REST API and Flutter mobile app.

## 📋 Current Status

### ✅ What's Working
- **FastAPI Backend** - Fully functional REST API with 10+ endpoints
- **PostgreSQL Database** - Persistent storage with async ORM
- **Sensor Management** - Add/remove/list sensors from PurpleAir network
- **Location Search** - Search by city/coordinate and find nearby sensors
- **Real-time Readings** - Fetch latest air quality data with AQI calculations
- **Authentication** - JWT-based researcher login
- **Infrastructure** - Docker setup with PostgreSQL + Redis

### 🚧 Known Issues
- **Flutter App**: "No sensors found" - Issue with API client connectivity
- **Location Search**: API exceptions when searching location
- **Backend Connection**: Emulator/device can't reach backend on localhost

**→ See [docs/NEXT_STEPS.md](docs/NEXT_STEPS.md) for detailed diagnostics and fixes**

---

## 📚 Documentation

All additional documentation has been organized in the `docs/` folder:

- **[docs/NEXT_STEPS.md](docs/NEXT_STEPS.md)** - Detailed analysis of known issues and how to fix them
- **[docs/PROJECT_STRUCTURE.md](docs/PROJECT_STRUCTURE.md)** - Complete project layout and file descriptions
- **[docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md)** - Feature implementation roadmap
- **[docs/IMPLEMENTATION_SUMMARY.md](docs/IMPLEMENTATION_SUMMARY.md)** - Summary of what's been built
- **[docs/api.md](docs/api.md)** - API reference documentation
- **[docs/architecture.md](docs/architecture.md)** - System architecture deep-dive

---

## 🚀 Quick Start

### Prerequisites
- Python 3.11+
- Docker & Docker Compose
- Flutter SDK (for mobile development)

### 1. Start Infrastructure
```bash
cd c:\Users\yuval\App
docker-compose up -d
```

### 2. Configure Environment
```bash
cd backend
cp .env.example .env
# Edit .env and add your PurpleAir API key
```

### 3. Start Backend API
```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload
```

API available at: http://localhost:8000
- Swagger docs: http://localhost:8000/docs
- Health check: http://localhost:8000/health

### 4. Test Backend
```bash
# Get all sensors
curl http://localhost:8000/api/v1/sensors/

# Get latest readings
curl http://localhost:8000/api/v1/readings/latest

# Search by location
curl "http://localhost:8000/api/v1/map/bounds?query=New%20York"
```

### 5. Start Flutter App (After Backend is Running)
```bash
cd mobile
flutter pub get
flutter run

# For Android emulator (use correct API URL):
flutter run -d emulator-5554
```

---

## 🏗️ Architecture

```
PurpleAir API
    ↓ (polls every 5 min)
Celery Worker
    ↓ (processes)
PostgreSQL Database
    ↓
FastAPI Backend (:8000)
    ├─ Flutter Mobile App
    ├─ Web Dashboard (future)
    └─ Third-party Integrations
```

### Key Components

| Component | Tech | Location |
|-----------|------|----------|
| Backend API | FastAPI + AsyncIO | `backend/app/main.py` |
| Database | PostgreSQL + SQLAlchemy | Port 5433 |
| Task Queue | Celery + Redis | Port 6379 |
| Mobile App | Flutter + Dart | `mobile/` |
| Config | Python Pydantic | `backend/app/core/config.py` |

---

## 📚 Project Structure

```
c:\Users\yuval\App\
├── backend/                    # FastAPI application
│   ├── app/
│   │   ├── api/v1/            # REST endpoints
│   │   ├── models/            # Database models
│   │   ├── schemas/           # Pydantic schemas
│   │   ├── repositories/      # Data access layer
│   │   ├── services/          # Business logic
│   │   ├── workers/           # Celery tasks
│   │   ├── core/              # Configuration
│   │   └── main.py            # FastAPI app
│   ├── tests/                 # Unit tests
│   ├── scripts/               # Setup scripts
│   ├── requirements.txt       # Dependencies
│   ├── .env.example          # Config template
│   └── alembic/              # Database migrations
├── mobile/                    # Flutter app
│   ├── lib/
│   │   ├── main.dart         # App entry point
│   │   ├── screens/          # UI screens
│   │   ├── models/           # Data models
│   │   ├── core/             # Config + services
│   │   └── providers/        # State management
│   └── pubspec.yaml
├── infra/
│   └── docker-compose.yml    # Dev infrastructure
├── docs/                     # Documentation (see links above)
├── .env                      # Local config (git-ignored)
├── .gitignore               # Git excludes
├── README.md                # This file
└── docker-compose.yml       # Docker compose for infrastructure
```

---

## 📡 API Endpoints

### Public Endpoints (No Auth Required)
```
GET    /health                              # Server status
GET    /api/v1/sensors/                     # List all sensors
GET    /api/v1/sensors/{id}                 # Get sensor details
GET    /api/v1/readings/latest              # Latest readings with AQI
GET    /api/v1/readings/sensor/{id}         # Historical sensor data
GET    /api/v1/map/bounds?query=...         # Search location
GET    /api/v1/map/sensors-in-bounds        # Sensors in geographic area
```

### Authenticated Endpoints (Requires JWT Token)
```
POST   /api/v1/auth/login                   # Get access token
POST   /api/v1/admin/monitor-sensor         # Add sensor to monitoring
GET    /api/v1/admin/monitored-sensors      # List monitored sensors
DELETE /api/v1/admin/monitor-sensor/{id}    # Stop monitoring sensor
GET    /api/v1/alerts/                      # Get alerts
```

Full documentation: http://localhost:8000/docs (when running)

---

## ⚙️ Configuration

### Environment Variables
Copy `.env.example` to `.env` and customize:

```env
# Database
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db

# Security
SECRET_KEY=<generate-with: python -c "import secrets; print(secrets.token_urlsafe(32))">

# PurpleAir API
PURPLEAIR_API_KEY=<your-api-key>
PURPLEAIR_GROUP_ID=<optional-group-id>

# Email (for alerts)
SMTP_HOST=smtp.gmail.com
SMTP_USERNAME=<your-email>
SMTP_PASSWORD=<app-password>

# Redis
REDIS_URL=redis://localhost:6379/0
```

---

## 🐛 Troubleshooting

### Backend Issues
```bash
# Check if backend is running
curl http://localhost:8000/health

# Check database connection
docker exec -it <postgres-container> psql -U air_user -d air_db

# View logs
tail -f backend/logs/app.log
```

### Flutter Issues
```bash
# Run with verbose logging
flutter run -v

# Clean build
flutter clean
flutter pub get
flutter run
```

### Common Problems

| Issue | Solution |
|-------|----------|
| "No sensors found" in Flutter | Check API URL in `constants.dart`, use `10.0.2.2:8000` for Android emulator |
| Location search error | Test with curl first: `curl "http://localhost:8000/api/v1/map/bounds?query=NYC"` |
| Backend won't start | Verify `.env` file, check port 8000 not in use |
| Database error | Ensure PostgreSQL running: `docker-compose ps` |

**For detailed troubleshooting, see [docs/NEXT_STEPS.md](docs/NEXT_STEPS.md)**

---

## 🔒 Security

### Development
- API keys in `.env` (git-ignored)
- Default CORS localhost only
- JWT tokens expire after 24 hours

### Production Checklist
- [ ] Change `SECRET_KEY` to random 32+ character string
- [ ] Set `DEBUG=false`
- [ ] Update `CORS_ORIGINS` to production domains
- [ ] Setup HTTPS reverse proxy (nginx)
- [ ] Rotate all API keys
- [ ] Enable database encryption
- [ ] Setup monitoring/logging

---

## 📊 Data Model

### Sensor
- `id` (UUID) - Unique identifier
- `provider_sensor_id` (int) - PurpleAir sensor index
- `name` (string) - Sensor name
- `latitude`, `longitude` - Location
- `created_at` (timestamp)

### Reading
- `id` (UUID)
- `sensor_id` (FK to Sensor)
- `timestamp` - When reading was taken
- `pm1_0`, `pm2_5`, `pm10_0` - Particulate matter
- `temperature_c`, `humidity`, `pressure` - Environmental data
- `aqi_value` - Air Quality Index (0-500+)
- `aqi_category` - Good/Moderate/Unhealthy/etc
- `aqi_color` - Hex color code for UI

---

## 🎯 Development Roadmap

### Phase 1: Fix Current Issues (This Week)
- Fix Flutter "no sensors found" error
- Fix location search exceptions
- Test end-to-end with real data

### Phase 2: Core Features (Next Week)
- Historical data charts (7-day trends)
- Sensor health monitoring
- Email alerts configuration
- Automatic data polling (Celery)

### Phase 3: Production Ready (Week After)
- HTTPS/SSL setup
- Performance optimization
- Comprehensive monitoring
- Cloud deployment

### Phase 4: Advanced Features (Future)
- Machine learning (anomaly detection)
- Public dashboard
- Community sensor submissions
- Smart home integrations

**→ See [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md) for detailed implementation plan**

---

## 📞 Support & Resources

- **API Documentation**: http://localhost:8000/docs
- **PurpleAir API**: https://develop.purpleair.com/
- **FastAPI Guide**: https://fastapi.tiangolo.com/
- **Flutter Docs**: https://flutter.dev/docs
- **PostgreSQL**: https://www.postgresql.org/docs/

---

## 🔑 Key Files

| File | Purpose |
|------|---------|
| `backend/app/main.py` | FastAPI app entry point |
| `backend/app/core/config.py` | Configuration management |
| `backend/app/api/v1/*.py` | API endpoints |
| `mobile/lib/main.dart` | Flutter app entry point |
| `mobile/lib/core/config/constants.dart` | Mobile configuration |
| `.env` | Local environment (git-ignored) |
| `.env.example` | Configuration template |
| `docker-compose.yml` | Infrastructure setup |

---

## 📝 License

[License TBD]

---

## ⚡ Next Steps

1. **Read [docs/NEXT_STEPS.md](docs/NEXT_STEPS.md)** - Understand known issues and fixes
2. **Run backend and test with curl** - Verify what works
3. **Debug Flutter connectivity** - Fix "no sensors" error
4. **Test end-to-end** - Ensure data flows app → backend → database
5. **Deploy to production** - Use infrastructure as code
6. **Review [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md)** - Understand future features

---

**Status:** Actively in development. Backend functional, frontend in debugging phase.

**For detailed setup and troubleshooting, see the [docs/](docs/) folder.**
