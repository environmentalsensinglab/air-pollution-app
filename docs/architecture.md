# Air Quality Monitoring System - Complete Architecture

## 🏗️ **System Overview**

This is a comprehensive air quality monitoring system that polls PurpleAir sensors, processes dual-channel data, detects sensor health issues, and provides real-time alerts. The system supports both authenticated researchers and public users with role-based access control.

---

## 📁 **Project Structure & File Purposes**

### **Root Directory**
```
c:\Users\yuval\App\
├── README.md                    # Main project overview
├── SETUP_GUIDE.md              # Complete setup instructions
├── .gitignore                   # Git ignore rules
├── .github\                     # GitHub configuration
│   └── copilot-instructions.md # AI assistant guidelines
├── backend\                     # Python FastAPI backend
├── mobile\                      # Flutter mobile application
├── docs\                        # Documentation files
└── raw_pull_example\           # PurpleAir API examples
```

### **Backend Directory Structure**
```
backend/
├── .env.example                 # Environment template
├── requirements.txt             # Python dependencies
├── alembic.ini                  # Database migration config
├── alembic/                     # Database migrations
│   ├── env.py                   # Alembic environment setup
│   └── versions/                # Migration files
│       └── 001_comprehensive_schema.py  # Main schema migration
├── scripts/                     # Utility scripts
│   └── create_researcher.py     # First-time researcher setup
└── app/                         # Main application code
    ├── __init__.py
    ├── main.py                  # FastAPI application entry point
    ├── dependencies.py          # Shared dependencies
    ├── api/                     # API endpoints
    │   └── v1/                  # API version 1
    │       ├── __init__.py
    │       ├── auth.py          # Authentication endpoints
    │       ├── admin.py         # Sensor management (researchers)
    │       ├── alerts.py        # Alert management
    │       ├── readings.py      # Sensor data endpoints
    │       └── sensors.py       # Sensor information (public)
    ├── core/                    # Core system components
    │   ├── __init__.py
    │   ├── config.py            # Application configuration
    │   ├── database.py          # Database connection setup
    │   ├── security.py          # Authentication/password handling
    │   ├── security_middleware.py  # Rate limiting, headers
    │   ├── purpleair_config.py  # PurpleAir API configuration
    │   ├── cache.py             # Redis caching
    │   └── logging.py           # Logging configuration (empty)
    ├── models/                  # Database models (SQLAlchemy)
    │   ├── __init__.py
    │   ├── user.py              # User authentication model
    │   ├── sensor.py            # Sensor metadata model
    │   ├── monitored_sensor.py  # Active monitoring list
    │   ├── reading.py           # Sensor data (dual-channel)
    │   ├── alert.py             # Alert management model
    │   └── api_key.py           # API key management model
    ├── schemas/                 # Pydantic schemas (API validation)
    │   ├── __init__.py
    │   ├── user.py              # User data structures
    │   ├── sensor.py            # Sensor data structures
    │   ├── monitored_sensor.py  # Monitoring data structures
    │   ├── reading.py           # Reading data structures
    │   └── alert.py             # Alert data structures
    ├── repositories/            # Data access layer
    │   ├── __init__.py
    │   ├── user.py              # User database operations
    │   ├── sensor.py            # Sensor database operations
    │   ├── reading.py           # Reading database operations
    │   └── alert.py             # Alert database operations
    ├── services/                # Business logic
    │   ├── __init__.py
    │   ├── aqi.py               # AQI calculation service
    │   ├── ingestion.py         # CSV data processing
    │   ├── email_notification_service.py  # Email alerts
    │   ├── sensor_health_monitor.py      # Health monitoring
    │   └── api_key_management.py         # API key management
    └── workers/                 # Background tasks
        ├── __init__.py
        ├── celery_app.py        # Celery configuration
        └── purpleair_poller.py  # PurpleAir data polling
```

---

## 🔄 **System Workflow & Data Pipeline**

### **1. Data Collection Pipeline**
```
PurpleAir API → Poller Worker → Health Monitor → Database → API Endpoints
```

**Detailed Flow:**
1. **Celery Worker** (`purpleair_poller.py`) runs every 5 minutes
2. **Queries PurpleAir API** for all sensors in `monitored_sensors` table
3. **Extracts dual-channel data** (Channel A & B) for each sensor
4. **Health Monitor** (`sensor_health_monitor.py`) analyzes data:
   - Detects channel disagreement (>25% difference)
   - Identifies outlier readings vs other sensors
   - Checks sensor online/offline status
   - Creates alerts if issues found
5. **Stores readings** in database with computed averages
6. **Email Service** sends notifications if critical alerts

### **2. Authentication & Authorization Pipeline**
```
Login Request → Security Service → JWT Token → Middleware → Role Check → API Access
```

**Detailed Flow:**
1. **User submits** email/password to `/api/v1/auth/login`
2. **Security Service** (`core/security.py`) verifies password with BCrypt
3. **JWT token generated** with user role and expiration
4. **Security Middleware** (`core/security_middleware.py`) validates token on protected endpoints
5. **Role-based access** enforced: researchers vs public users

### **3. Alert Management Pipeline**
```
Data Anomaly → Alert Created → Email Notification → Researcher Action → Alert Resolved
```

**Detailed Flow:**
1. **Health Monitor** detects sensor issue during polling
2. **Alert record** created in database with severity level
3. **Email Notification Service** sends alert (with throttling rules)
4. **Researcher** views alert via `/api/v1/alerts/` endpoint
5. **Alert resolution** marked via API when issue addressed

---

## 🛠️ **Component Integration Map**

### **Core Components**

#### **Database Models Integration**
```
User ←→ UserSession (1:many)
User ←→ KeyOperationLog (1:many)
Sensor ←→ MonitoredSensor (1:1, optional)
Sensor ←→ Reading (1:many)
Sensor ←→ SensorAlert (1:many)
APIKeyVersion ←→ KeyRotationRequest (1:many)
```

#### **Service Dependencies**
```
API Endpoints
    ↓ depends on
Repositories
    ↓ depends on
Database Models
    ↓ uses
Core Services (Security, Config, Database)
    ↓ integrates with
External Services (PurpleAir API, SMTP)
```

### **Key Integration Points**

#### **1. Authentication Integration**
- **Files involved:** `auth.py`, `security.py`, `user.py`, `security_middleware.py`
- **Purpose:** JWT-based authentication with role-based access
- **Integration:** Middleware validates tokens on all protected endpoints

#### **2. Data Collection Integration**
- **Files involved:** `purpleair_poller.py`, `reading.py`, `sensor_health_monitor.py`
- **Purpose:** Automated data collection with health monitoring
- **Integration:** Celery worker calls poller → health monitor → database

#### **3. Alert System Integration**
- **Files involved:** `sensor_health_monitor.py`, `alert.py`, `email_notification_service.py`
- **Purpose:** Detect issues and notify researchers
- **Integration:** Health monitor creates alerts → email service sends notifications

#### **4. API Key Management Integration**
- **Files involved:** `api_key_management.py`, `api_key.py`, `purpleair_config.py`
- **Purpose:** Secure PurpleAir API key storage and rotation
- **Integration:** Poller uses encrypted keys → rotation service manages versions

---

## 🔐 **Security Architecture**

### **Authentication & Authorization**
- **JWT Tokens:** 24-hour expiration, secret key-based signing
- **Password Security:** BCrypt hashing with salt cost 12
- **Session Management:** Track active sessions, logout invalidation
- **Role-Based Access:** Researcher vs Public user permissions

### **API Security**
- **Rate Limiting:** 100/min unauthenticated, 1000/min authenticated
- **Security Headers:** CORS, XSS protection, content type validation
- **Input Validation:** Pydantic schemas for all API inputs
- **SQL Injection Prevention:** SQLAlchemy ORM parameterized queries

### **Data Protection**
- **API Key Encryption:** Fernet symmetric encryption for PurpleAir keys
- **Database Security:** Connection pooling, prepared statements
- **Email Security:** SMTP authentication, no password logging

---

## 📊 **Database Schema**

### **Core Tables**
- **users:** Researcher and public user accounts
- **user_sessions:** Active JWT session tracking
- **sensors:** Sensor metadata from PurpleAir
- **monitored_sensors:** Which sensors to actively poll
- **readings:** Dual-channel sensor data with health status
- **sensor_alerts:** Health alerts and notifications
- **api_key_versions:** Encrypted API key storage with versioning

### **Key Relationships**
- One sensor can have many readings (time series data)
- One sensor can have many alerts (ongoing health issues)
- One user can have many sessions (multiple logins)
- API keys support versioning for rotation without downtime

---

## 🌐 **Public vs Researcher Access**

### **Public User Access (No Authentication)**
- **Endpoints:**
  - `GET /api/v1/sensors/` - View all sensors
  - `GET /api/v1/readings/latest` - Latest readings for map
  - `GET /api/v1/readings/sensor/{id}` - Historical data (read-only)
  - `GET /api/v1/readings/sensor/{id}/latest` - Current sensor reading

### **Researcher Access (Authentication Required)**
- **Additional Endpoints:**
  - `POST /api/v1/auth/login` - Login to get JWT token
  - `GET /api/v1/auth/me` - Current user profile
  - `GET /api/v1/admin/monitored-sensors` - Manage monitoring list
  - `POST /api/v1/admin/monitor-sensor` - Add sensor to monitoring
  - `DELETE /api/v1/admin/monitor-sensor/{id}` - Remove from monitoring
  - `GET /api/v1/alerts/` - View and manage alerts
  - `POST /api/v1/readings/` - Create readings (for manual data import)
  - Access to **dual-channel A/B data** in reading responses
  - Access to **sensor health status** and **channel disagreement** data

### **Role Implementation**
- **Database:** `users.role` field: `"researcher"` or `"public"`
- **JWT Tokens:** Include role claim for authorization
- **Middleware:** `get_current_researcher()` dependency for protected endpoints
- **Response Filtering:** Public users see averaged data, researchers see A/B channels

---

## 🏃 **Development Workflow**

### **Starting the System**
1. **Database:** PostgreSQL + Redis (Docker or local)
2. **Migration:** `alembic upgrade head`
3. **Researcher Setup:** `python scripts/create_researcher.py`
4. **API Server:** `uvicorn app.main:app --reload`
5. **Background Worker:** `python -m app.workers.purpleair_poller`

### **Adding New Features**
1. **Model Changes:** Update `models/` → Create migration
2. **Business Logic:** Add to `services/`
3. **Data Access:** Update `repositories/`
4. **API Endpoints:** Add to `api/v1/`
5. **Validation:** Update `schemas/`

---

## 📈 **Performance & Scalability**

### **Database Optimizations**
- **Connection Pooling:** 10 base + 20 overflow connections
- **Indexes:** Time-based queries, sensor lookups, health status
- **Retention Policies:** 30-day reading retention, 90-day alert retention

### **Caching Strategy**
- **Redis TTL:** 5-minute cache (matches polling interval)
- **Latest Readings:** Cached for map display performance
- **Sensor List:** Cached for mobile app efficiency

### **Background Processing**
- **Celery Workers:** Async polling and health monitoring
- **Health Checks:** Real-time sensor status monitoring
- **Email Throttling:** Prevent notification spam

---

## ⚡ **External Dependencies**

### **APIs**
- **PurpleAir API:** Real-time sensor data (`develop.purpleair.com`)
- **SMTP Services:** Email notifications (Gmail, SendGrid, AWS SES)

### **Infrastructure**
- **PostgreSQL 15+:** Primary database with async support
- **Redis 6+:** Background tasks and caching
- **Python 3.11+:** Runtime environment

### **Python Packages**
- **FastAPI:** Web framework with automatic OpenAPI docs
- **SQLAlchemy:** Async ORM with PostgreSQL support
- **Alembic:** Database migrations
- **Celery:** Background task processing
- **Pydantic:** Data validation and serialization
- **Cryptography:** API key encryption
- **Pandas:** CSV data processing

---

## 🚨 **Error Handling & Monitoring**

### **Application Monitoring**
- **Health Endpoints:** `/health` for basic, `/health/detailed` for comprehensive
- **Logging:** Structured JSON logging with correlation IDs
- **Error Tracking:** Built-in error handling with proper HTTP status codes

### **Sensor Health Monitoring**
- **Channel Disagreement:** >25% difference between A/B channels
- **Outlier Detection:** 3+ standard deviations from other sensors
- **Offline Detection:** No data for 15+ minutes
- **API Rate Limits:** Automatic retry with exponential backoff

### **Alert Management**
- **Severity Levels:** Critical, Warning, Info
- **Email Throttling:** Max 1 email/hour per sensor, 10/hour total
- **Alert Resolution:** Manual researcher acknowledgment
- **Notification History:** Full audit trail of alerts sent

---

## 🔧 **Configuration Management**

### **Environment Variables** (`.env`)
- **Database:** Connection strings, pool settings
- **Security:** JWT secrets, password policies
- **PurpleAir:** API keys, polling intervals
- **Email:** SMTP credentials, notification settings
- **Application:** Debug mode, CORS origins, rate limits

### **Application Config** (`core/config.py`)
- **Centralized Settings:** Pydantic-based configuration
- **Environment Detection:** Development vs production modes
- **Validation:** Automatic config validation on startup

---

This architecture supports a production-ready air quality monitoring system with enterprise-grade security, comprehensive health monitoring, and scalable data processing capabilities. The modular design allows for easy extension and maintenance while ensuring high availability and performance.
