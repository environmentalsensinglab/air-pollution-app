# Air Quality Monitoring System - Complete Setup Guide

## 🚀 Quick Start

This guide will help you set up the complete air quality monitoring system with dual-channel sensor data, authentication, email notifications, and health monitoring.

## 📋 Prerequisites

### System Requirements
- **Python 3.11+** (recommended 3.11 or 3.12)
- **PostgreSQL 15+** (local or hosted)
- **Redis 6+** (for background tasks and caching)
- **Git** (to clone the repository)

### External Services
- **SMTP Email Service** (Gmail, SendGrid, AWS SES, etc.)
- **PurpleAir API Key** (free from PurpleAir)

---

## 📦 Installation Steps

### 1. Clone and Setup Environment

```bash
# Clone the repository
git clone <your-repository-url>
cd <your-project-name>

# Create Python virtual environment
python -m venv venv

# Activate virtual environment
# On Windows:
venv\Scripts\activate
# On macOS/Linux:
source venv/bin/activate

# Install Python dependencies
cd backend
pip install -r requirements.txt
```

### 2. Database Setup

#### Option A: Local PostgreSQL

```bash
# Install PostgreSQL (if not already installed)
# Windows: Download from https://www.postgresql.org/download/
# macOS: brew install postgresql
# Ubuntu: apt-get install postgresql postgresql-contrib

# Create database and user
sudo -u postgres psql

CREATE DATABASE air_db;
CREATE USER air_user WITH PASSWORD 'air_password';
GRANT ALL PRIVILEGES ON DATABASE air_db TO air_user;
\q
```

#### Option B: Docker PostgreSQL (Recommended)

```bash
# Create docker-compose.yml in project root
version: '3.8'
services:
  postgres:
    image: postgres:15
    environment:
      POSTGRES_DB: air_db
      POSTGRES_USER: air_user
      POSTGRES_PASSWORD: air_password
    ports:
      - "5433:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"

volumes:
  postgres_data:

# Start services
docker-compose up -d
```

### 3. Environment Configuration

Create `.env` file in the `backend/` directory:

```bash
# Copy example environment file
cp .env.example .env

# Edit the .env file with your configuration
nano .env
```

**Required Environment Variables:**

```env
# === DATABASE ===
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db

# === SECURITY ===
SECRET_KEY=your-super-secret-key-here-generate-a-strong-one-32-chars-minimum
ACCESS_TOKEN_EXPIRE_HOURS=24

# === PURPLEAIR API ===
PURPLEAIR_API_KEY=your-purpleair-api-key-here
PURPLEAIR_GROUP_ID=your-group-id-if-applicable

# === EMAIL CONFIGURATION ===
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=your-email@gmail.com
SMTP_PASSWORD=your-app-password-here
SMTP_FROM_EMAIL=noreply@yourapp.com
SMTP_FROM_NAME=Air Quality Monitor

# === REDIS ===
REDIS_URL=redis://localhost:6379/0

# === APPLICATION ===
ENVIRONMENT=development
DEBUG=true
CORS_ORIGINS=["http://localhost:3000","http://127.0.0.1:3000"]
```

### 4. Database Migration

```bash
# Initialize Alembic (if not already done)
cd backend
alembic init alembic

# Create initial migration
alembic revision --autogenerate -m "Initial schema with dual-channel support"

# Apply migration
alembic upgrade head
```

### 5. Create First Researcher Account

```bash
# Run the researcher creation script
cd backend
python scripts/create_researcher.py \
    --email researcher@example.com \
    --password securepass123 \
    --name "Dr. Smith" \
    --notification-email alerts@example.com

# Expected output:
# ✅ Researcher account created successfully!
# Email: researcher@example.com
# Can now login via /api/v1/auth/login
```

---

## 🔧 Configuration Details

### PurpleAir API Key Setup

1. **Get API Key:**
   - Visit: https://develop.purpleair.com/
   - Create account and generate API key
   - Copy the key (format: `XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXX`)

2. **Find Group ID (Optional):**
   - If monitoring specific group of sensors
   - Contact PurpleAir support for group ID
   - Leave blank if monitoring individual sensors

### Email Configuration Examples

#### Gmail Setup (Recommended for Development)

```env
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=your-gmail@gmail.com
SMTP_PASSWORD=your-app-password  # NOT your Gmail password!
```

**Generate Gmail App Password:**
1. Enable 2FA on Gmail account
2. Go to: Google Account Settings > Security > App passwords
3. Generate password for "Mail" application
4. Use this 16-character password in SMTP_PASSWORD

#### SendGrid Setup (Recommended for Production)

```env
SMTP_HOST=smtp.sendgrid.net
SMTP_PORT=587
SMTP_USERNAME=apikey
SMTP_PASSWORD=your-sendgrid-api-key
```

#### AWS SES Setup

```env
SMTP_HOST=email-smtp.us-east-1.amazonaws.com
SMTP_PORT=587
SMTP_USERNAME=your-ses-smtp-username
SMTP_PASSWORD=your-ses-smtp-password
```

### Security Configuration

#### Generate Secure Secret Key

```bash
# Python method
python -c "import secrets; print(secrets.token_urlsafe(32))"

# Output example: 'kX4j6VvQm1FzN8pLsR3dUwY9nMc7gHtB5qE2fA1xZ6iO8uI4rT9'
```

#### CORS Origins Setup

For development:
```env
CORS_ORIGINS=["http://localhost:3000","http://127.0.0.1:3000","http://localhost:8080"]
```

For production (replace with your actual domains):
```env
CORS_ORIGINS=["https://yourdomain.com","https://www.yourdomain.com"]
```

---

## 🚀 Starting the Application

### Development Mode

```bash
# Terminal 1: Start the API server
cd backend
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# Terminal 2: Start the PurpleAir polling worker
cd backend
python -m app.workers.purpleair_poller

# Terminal 3: Start Celery worker (if using background jobs)
cd backend
celery -A app.workers.celery_app worker --loglevel=info
```

### Production Mode

```bash
# Use a process manager like supervisor or systemd
# Example with Gunicorn:
cd backend
gunicorn app.main:app -w 4 -k uvicorn.workers.UvicornWorker --bind 0.0.0.0:8000
```

---

## ✅ Verification Steps

### 1. Test API Connectivity

```bash
# Health check
curl http://localhost:8000/health

# Expected response:
# {"status":"ok","timestamp":"2024-01-01T12:00:00Z"}
```

### 2. Test Authentication

```bash
# Login
curl -X POST "http://localhost:8000/api/v1/auth/login" \
     -H "Content-Type: application/json" \
     -d '{
       "email": "researcher@example.com",
       "password": "securepass123"
     }'

# Expected response:
# {
#   "access_token": "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9...",
#   "token_type": "bearer",
#   "expires_in": 86400
# }
```

### 3. Test Sensor Monitoring

```bash
# Add a sensor to monitoring (replace TOKEN with your JWT token)
curl -X POST "http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=72171&name=Test%20Sensor" \
     -H "Authorization: Bearer YOUR_TOKEN_HERE"

# Check monitored sensors
curl -H "Authorization: Bearer YOUR_TOKEN_HERE" \
     "http://localhost:8000/api/v1/admin/monitored-sensors"
```

### 4. Test Email Notifications

The system will automatically send test emails when sensors have errors. To manually test:

```bash
# Check logs for email sending
tail -f backend/logs/app.log | grep "email"
```

---

## 📊 Initial Sensor Setup

### Adding Sensors to Monitor

1. **Find PurpleAir Sensor Index:**
   - Visit: https://map.purpleair.com/
   - Click on desired sensor
   - Note the sensor number in URL or popup

2. **Add via API:**
   ```bash
   curl -X POST \
     "http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=SENSOR_NUMBER&name=Sensor%20Name" \
     -H "Authorization: Bearer YOUR_TOKEN"
   ```

3. **Verify Monitoring:**
   - Check admin panel: `http://localhost:8000/api/v1/admin/monitored-sensors`
   - Wait 5-10 minutes for first polling cycle
   - Check readings: `curl http://localhost:8000/api/v1/readings/latest`

---

## 🔧 Advanced Configuration

### Performance Tuning

#### Database Connection Pool
```env
DB_POOL_SIZE=10
DB_MAX_OVERFLOW=20
DB_POOL_TIMEOUT=30
```

#### Caching Settings
```env
CACHE_TTL_SECONDS=300  # 5 minutes (matches polling interval)
```

#### Rate Limiting
```env
RATE_LIMIT_PER_MINUTE=100  # Per IP
RATE_LIMIT_AUTH_PER_MINUTE=1000  # Per authenticated user
```

### Email Notification Tuning

```env
# Alert thresholds
CHANNEL_DISAGREEMENT_THRESHOLD=25  # Percent difference between A/B channels
OUTLIER_STD_DEVIATIONS=3.0
SENSOR_OFFLINE_MINUTES=15

# Email throttling
MAX_EMAILS_PER_SENSOR_PER_HOUR=1
MAX_EMAILS_PER_HOUR_TOTAL=10
```

### Monitoring and Health Checks

#### Application Health Endpoint
```bash
# Basic health check
curl http://localhost:8000/health

# Detailed health with database check
curl http://localhost:8000/health/detailed
```

#### Log Monitoring
```bash
# Application logs
tail -f backend/logs/app.log

# Error logs only
tail -f backend/logs/app.log | grep ERROR

# Email notification logs
tail -f backend/logs/app.log | grep "email\|notification"
```

---

## 🐛 Troubleshooting

### Common Issues

#### Database Connection Failed
```
Error: could not connect to server
```
**Solution:**
1. Verify PostgreSQL is running: `pg_isready`
2. Check DATABASE_URL in .env file
3. Test connection: `psql $DATABASE_URL`

#### PurpleAir API Rate Limiting
```
Error: 429 Too Many Requests
```
**Solution:**
1. Verify API key is correct
2. Reduce polling frequency if monitoring many sensors
3. Check PurpleAir API limits: https://develop.purpleair.com/

#### Email Sending Failed
```
Error: SMTP authentication failed
```
**Solution:**
1. Verify SMTP credentials in .env
2. For Gmail: Use App Password, not account password
3. Test SMTP connection manually

#### Authentication Not Working
```
Error: 401 Unauthorized
```
**Solution:**
1. Verify JWT token is not expired
2. Check SECRET_KEY in .env
3. Recreate researcher account if needed

#### No Sensor Data
```
No readings in /api/v1/readings/latest
```
**Solution:**
1. Verify sensors are added to monitoring
2. Check polling worker is running
3. Verify PurpleAir API key has access to sensors
4. Check logs for polling errors

### Debug Mode

Enable detailed logging:
```env
DEBUG=true
LOG_LEVEL=DEBUG
```

View detailed logs:
```bash
tail -f backend/logs/app.log | grep DEBUG
```

---

## 📚 API Documentation

Once the server is running, access interactive API documentation:

- **Swagger UI:** http://localhost:8000/docs
- **ReDoc:** http://localhost:8000/redoc

### Key Endpoints

#### Public Endpoints (No Authentication)
- `GET /api/v1/sensors/` - List all sensors
- `GET /api/v1/readings/latest` - Latest readings for map display
- `GET /api/v1/readings/sensor/{id}` - Historical data for charts

#### Authenticated Endpoints (Researcher Only)
- `POST /api/v1/auth/login` - Login
- `GET /api/v1/auth/me` - Current user profile
- `GET /api/v1/admin/monitored-sensors` - Sensor management
- `GET /api/v1/alerts/` - Alert management
- `POST /api/v1/readings/` - Create sensor readings (system use)

---

## 🔒 Security Best Practices

### Production Deployment

1. **Environment Variables:**
   ```bash
   # NEVER commit .env to version control
   echo ".env" >> .gitignore

   # Use environment-specific configs
   cp .env .env.production
   ```

2. **Database Security:**
   ```sql
   -- Create read-only user for monitoring tools
   CREATE USER monitor_user WITH PASSWORD 'monitor_pass';
   GRANT CONNECT ON DATABASE air_db TO monitor_user;
   GRANT USAGE ON SCHEMA public TO monitor_user;
   GRANT SELECT ON ALL TABLES IN SCHEMA public TO monitor_user;
   ```

3. **HTTPS Setup:**
   ```bash
   # Use reverse proxy (nginx/caddy) with SSL
   # Never run FastAPI directly exposed to internet
   ```

4. **Firewall Rules:**
   ```bash
   # Only allow necessary ports
   ufw allow 22    # SSH
   ufw allow 80    # HTTP (redirects to HTTPS)
   ufw allow 443   # HTTPS
   ufw deny 8000   # Block direct API access
   ```

### API Key Security

- Store PurpleAir API key in environment variable only
- Never log or expose API key in responses
- Rotate API key if compromised
- Monitor API key usage via PurpleAir dashboard

---

## 📞 Support

### Getting Help

1. **Check Logs:** Always check application logs first
2. **Review Configuration:** Verify all environment variables
3. **Test Components:** Test database, email, API key separately
4. **Documentation:** Review API docs at `/docs` endpoint

### Monitoring in Production

Recommended monitoring setup:
- **Application logs** → Centralized logging (ELK stack, Datadog)
- **Database performance** → pgAdmin, pg_stat_statements
- **API performance** → APM tools (New Relic, Datadog)
- **Email delivery** → SMTP provider dashboard
- **Alert notifications** → Additional monitoring tools

---

## 🎯 Next Steps

After successful setup:

1. **Configure Sensors:** Add your PurpleAir sensors to monitoring
2. **Test Alerts:** Simulate sensor errors to verify email notifications
3. **Frontend Integration:** Connect your Flutter mobile app
4. **Backup Strategy:** Set up database backups
5. **Monitoring:** Set up production monitoring and alerting
6. **Documentation:** Document your specific sensor locations and configurations

---

## 📄 Configuration Files Reference

All configuration files are included in this repository:

- `backend/.env.example` - Environment variables template
- `backend/alembic/alembic.ini` - Database migration settings
- `backend/app/core/config.py` - Application configuration
- `backend/app/core/purpleair_config.py` - PurpleAir API settings
- `docker-compose.yml` - Development services setup

Customize these files according to your environment and requirements.

**🎉 Congratulations! Your air quality monitoring system should now be fully operational with dual-channel monitoring, authentication, email alerts, and comprehensive health monitoring.**