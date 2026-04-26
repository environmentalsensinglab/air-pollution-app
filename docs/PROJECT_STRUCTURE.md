# 🌡️ Air Quality Monitoring System - Project Structure

This document describes the organized project structure and how to use each component.

## 📁 Project Structure

```
c:\Users\yuval\App\
├── backend/                    # FastAPI backend application
│   ├── app/                    # Core application code
│   │   ├── api/               # API endpoints and routes
│   │   ├── core/              # Configuration and database
│   │   ├── models/            # SQLAlchemy database models
│   │   └── main.py           # FastAPI application entry point
│   ├── alembic/               # Database migration management
│   ├── tests/                 # All test files (organized)
│   ├── scripts/               # Setup and utility scripts
│   ├── utilities/             # Debug and development tools
│   ├── .env                   # Environment configuration
│   ├── .env.example          # Environment template
│   ├── alembic.ini           # Database migration config
│   ├── requirements.txt       # Python dependencies
│   ├── run_app.py            # Application launcher
│   └── create_admin.py       # Admin user creation
├── infra/                     # Infrastructure and deployment
│   └── docker-compose.yml    # PostgreSQL + Redis containers
├── docs/                      # Documentation
└── .github/                   # GitHub configuration
```

## 🚀 Quick Start (After Setup)

### 1. Start Infrastructure
```bash
cd infra
docker-compose up -d
```

### 2. Run Application
```bash
cd backend
python run_app.py
```

### 3. Access System
- **API Documentation:** http://localhost:8000/docs
- **Admin Login:** admin@airquality.local / admin123
- **Health Check:** http://localhost:8000/health

### 4. Stop Everything
```bash
cd infra
docker-compose down
```

## 📁 Directory Details

### `backend/tests/` - Testing Suite
- **test_database.py** - Database connectivity and schema validation
- **test_read_access.py** - PurpleAir API authentication testing
- **test_polling.py** - Individual sensor data polling
- **test_group_bulk_polling.py** - Efficient group data polling (RECOMMENDED)
- **test_group_polling.py** - Comprehensive group monitoring test

### `backend/scripts/` - Setup Scripts
- **create_group.py** - PurpleAir group creation with your sensors
- **add_remaining_sensors.py** - Add missing sensors to existing group

### `backend/utilities/` - Development Tools
- **debug_api_syntax.py** - PurpleAir API endpoint debugging
- **debug_group_membership.py** - Group membership troubleshooting

### `backend/app/` - Core Application
- **main.py** - FastAPI app with all endpoints
- **core/config.py** - Environment settings and configuration
- **models/** - Database models for users, sensors, readings, alerts
- **api/** - REST API endpoints for frontend integration

## ✅ System Status

### **COMPLETED ✅**
- PostgreSQL database with full schema
- Redis caching layer
- PurpleAir API integration (read + write)
- Group "Yuval Air Quality Monitoring" (ID: 2815)
- 5 sensors properly configured and monitored:
  - Lea Imenu 81 (307418)
  - Rahel Imenu 21 (307422)
  - zivony 41 (307448)
  - Keshet 32 (307434)
  - Tomer 13 (307444)
- Admin authentication system
- Real-time data polling and aggregation
- Comprehensive API with documentation

### **TESTING STATUS ✅**
- ✅ Database connectivity verified
- ✅ PurpleAir API access confirmed
- ✅ Group creation and sensor management working
- ✅ Bulk data polling optimized and functional
- ✅ FastAPI application serving all endpoints
- ✅ Docker infrastructure stable

## 📊 API Endpoints Available

- `GET /health` - System health check
- `GET /api/v1/sensors/` - List all monitored sensors
- `GET /api/v1/readings/` - Get sensor readings data
- `POST /api/v1/auth/login` - Admin authentication
- `GET /api/v1/alerts/` - Air quality alerts management
- Full interactive documentation at `/docs`

## 🔧 Configuration Files

### `.env` - Environment Configuration
Contains all API keys, database URLs, and system settings.
**⚠️ Never commit this file - contains secrets!**

### `.env.example` - Configuration Template
Template showing all required environment variables with descriptions.

### `docker-compose.yml` - Infrastructure
Defines PostgreSQL and Redis containers with proper networking.

## 🎯 Monitoring Capabilities

Your system currently monitors:
- **Real-time PM2.5 levels** across 5 sensors
- **Temperature and humidity** environmental data
- **Air quality classifications** (Good/Moderate/Unhealthy)
- **Sensor health and connectivity** status
- **Group-based data aggregation** and statistics

## 📈 Data Flow

1. **PurpleAir API** → Bulk group data polling (every 5 minutes)
2. **Data Processing** → Parse and validate sensor readings
3. **Database Storage** → PostgreSQL with dual-channel support
4. **API Endpoints** → Serve data to frontend applications
5. **Real-time Monitoring** → Live air quality assessment

---

**Next Steps:** See `DEVELOPMENT_ROADMAP.md` for frontend development and advanced features.