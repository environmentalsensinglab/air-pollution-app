# 🚀 **First Test Run Guide - Exact Steps**

This guide walks you through **exactly** what you need to do to get your air quality monitoring system running locally and see it working end-to-end, including polling, database integration, and calculations.

---

## 📋 **Prerequisites Check**

Before starting, verify you have:
- **Python 3.11+** installed (`python --version`)
- **PostgreSQL** or **Docker** installed
- **PurpleAir API key** from https://develop.purpleair.com/
- **Email account** for notifications (Gmail recommended for testing)

---

## 🔧 **Step 1: Install Dependencies**

```bash
cd c:/Users/yuval/App/backend
pip install -r requirements.txt
```

**Expected output:**
```
Successfully installed fastapi uvicorn sqlalchemy asyncpg alembic celery redis passlib python-jose cryptography pandas fastapi-mail jinja2 aiosmtplib slowapi python-json-logger python-dotenv pydantic...
```

**If you get errors:** Make sure you're in a virtual environment and Python 3.11+ is installed.

---

## 🗄️ **Step 2: Database Setup**

### **Option A: Docker (Recommended)**
Create `docker-compose.yml` in project root:
```yaml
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
```

```bash
docker-compose up -d
```

### **Option B: Local PostgreSQL**
```sql
CREATE DATABASE air_db;
CREATE USER air_user WITH PASSWORD 'air_password';
GRANT ALL PRIVILEGES ON DATABASE air_db TO air_user;
```

---

## ⚙️ **Step 3: Configure Environment**

### **Copy Environment Template**
```bash
cd backend
cp .env.example .env
```

### **Edit .env File - YOU MUST MODIFY THESE:**

**Open `.env` in text editor and change these specific lines:**

#### **🔑 Line 35 - SECRET_KEY (REQUIRED)**
```env
# CHANGE THIS LINE:
SECRET_KEY=change-this-secret-key-in-production-use-32-or-more-random-chars

# TO SOMETHING LIKE:
SECRET_KEY=kX4j6VvQm1FzN8pLsR3dUwY9nMc7gHtB5qE2fA1xZ6iO8uI4rT9
```

**Generate a secure key:**
```bash
python -c "import secrets; print(secrets.token_urlsafe(32))"
```

#### **🌐 Lines 51 - PurpleAir API Key (REQUIRED)**
```env
# CHANGE THIS LINE:
PURPLEAIR_API_KEY=your-purpleair-api-key-here

# TO YOUR REAL API KEY:
PURPLEAIR_API_KEY=12345678-ABCD-1234-EFGH-1234567890AB
```

**How to get PurpleAir API key:**
1. Go to https://develop.purpleair.com/
2. Create account or login
3. Generate API key
4. Copy the UUID format key

#### **✉️ Lines 66-69 - Email Configuration (REQUIRED for alerts)**
```env
# CHANGE THESE LINES:
SMTP_HOST=smtp.gmail.com
SMTP_USERNAME=your-email@gmail.com
SMTP_PASSWORD=your-app-password-here

# TO YOUR ACTUAL EMAIL:
SMTP_HOST=smtp.gmail.com
SMTP_USERNAME=yourname@gmail.com
SMTP_PASSWORD=abcd efgh ijkl mnop
```

**Gmail App Password Setup:**
1. Enable 2-Factor Authentication on Gmail
2. Go to: Google Account > Security > App passwords
3. Generate password for "Mail"
4. Use the 16-character password (not your Gmail password)

#### **🗄️ Line 19 - Database URL (Check this)**
```env
# This should work with Docker setup:
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db

# If using local PostgreSQL on port 5432:
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5432/air_db
```

#### **Other lines you can leave as-is for testing:**
- Redis URL (line 90)
- CORS origins (line 108)
- Rate limiting (lines 112-114)
- Log level (line 121)

---

## 🗂️ **Step 4: Database Migration**

```bash
cd backend
alembic upgrade head
```

**Expected output:**
```
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
INFO  [alembic.runtime.migration] Running upgrade  -> 001_comprehensive_schema, Add dual-channel support and comprehensive authentication system
```

**If you get errors:**
- Check DATABASE_URL is correct
- Ensure PostgreSQL is running (`docker ps` should show postgres container)
- Check database credentials

---

## 👤 **Step 5: Create Researcher Account**

```bash
cd backend
python scripts/create_researcher.py \
    --email test@example.com \
    --password testpass123 \
    --name "Test Researcher"
```

**Expected output:**
```
🔬 Air Quality Monitoring System - Researcher Account Creation
============================================================
1. Testing database connection...
✅ Database connection successful
2. Checking for existing accounts...
3. Creating researcher account...
✅ Researcher account created successfully!
   Email: test@example.com
   Name: Test Researcher
   Role: researcher
   ...
```

**Save these credentials - you'll need them to login!**

---

## 🏃 **Step 6: Start the System**

### **Terminal 1: API Server**
```bash
cd backend
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

**Expected output:**
```
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
INFO:     Started reloader process [12345] using watchgod
INFO:     Started server process [12346]
INFO:     Application startup complete.
```

### **Terminal 2: Background Polling Worker**
```bash
cd backend
python -m app.workers.purpleair_poller
```

**Expected output:**
```
INFO: Starting PurpleAir poller...
INFO: Polling interval: 5 minutes
INFO: Monitoring 0 sensors
INFO: Next poll in 5 minutes
```

---

## ✅ **Step 7: Test the System**

### **Test 1: API Health Check**
```bash
curl http://localhost:8000/health
```

**Expected response:**
```json
{"status":"ok","timestamp":"2024-01-01T12:00:00Z"}
```

### **Test 2: Authentication**
```bash
curl -X POST "http://localhost:8000/api/v1/auth/login" \
     -H "Content-Type: application/json" \
     -d '{
       "email": "test@example.com",
       "password": "testpass123"
     }'
```

**Expected response:**
```json
{
  "access_token": "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9...",
  "token_type": "bearer",
  "expires_in": 86400
}
```

**Save the access_token - you'll need it for authenticated requests!**

### **Test 3: View API Documentation**
Open browser to: http://localhost:8000/docs

You should see the interactive FastAPI documentation with all endpoints.

### **Test 4: Test Public Endpoints (No Auth Needed)**
```bash
# Public: View all sensors
curl http://localhost:8000/api/v1/sensors/

# Public: View latest readings
curl http://localhost:8000/api/v1/readings/latest
```

**Expected:** Empty arrays `[]` initially (no sensors being monitored yet)

---

## 📊 **Step 8: Add Your First Sensor**

### **Find a PurpleAir Sensor**
1. Go to https://map.purpleair.com/
2. Click on any sensor near you
3. Note the **sensor number** from URL or popup (e.g., `72171`)

### **Add Sensor to Monitoring**
```bash
# Replace YOUR_TOKEN with the access_token from Step 7, Test 2
# Replace 72171 with your chosen sensor number
curl -X POST "http://localhost:8000/api/v1/admin/monitor-sensor?sensor_index=72171&name=My%20Test%20Sensor" \
     -H "Authorization: Bearer YOUR_TOKEN"
```

**Expected response:**
```json
{
  "status": "success",
  "sensor_index": 72171,
  "name": "My Test Sensor",
  "message": "Now monitoring sensor 72171 (My Test Sensor)",
  "added_by": "test@example.com",
  "timestamp": "2024-01-01T12:00:00Z"
}
```

### **Verify Sensor Added**
```bash
curl -H "Authorization: Bearer YOUR_TOKEN" \
     "http://localhost:8000/api/v1/admin/monitored-sensors"
```

**Expected response:**
```json
{
  "total": 1,
  "timestamp": "2024-01-01T12:00:00Z",
  "requested_by": "test@example.com",
  "sensors": [
    {
      "sensor_index": 72171,
      "name": "My Test Sensor",
      "is_active": true,
      "status": "⚠ Waiting for first poll",
      "minutes_since_poll": null
    }
  ]
}
```

---

## ⏰ **Step 9: Wait for First Data Collection**

The poller runs **every 5 minutes**. Wait about 5-8 minutes, then check:

### **Check Polling Logs**
In Terminal 2 (polling worker), you should see:
```
INFO: Starting poll cycle...
INFO: Fetching data for 1 monitored sensors
INFO: Successfully polled sensor 72171 - received dual-channel data
INFO: Stored 1 readings in database
INFO: Poll cycle complete - next poll in 5 minutes
```

### **Verify Data Collection**
```bash
# Check if readings were collected
curl http://localhost:8000/api/v1/readings/latest
```

**Expected response:**
```json
[
  {
    "id": "...",
    "sensor_id": "...",
    "timestamp": "2024-01-01T12:00:00Z",
    "pm2_5": 12.5,
    "pm2_5_avg": 12.8,
    "pm2_5_atm_a": 12.3,
    "pm2_5_atm_b": 13.1,
    "temperature_c": 22.1,
    "humidity": 45.2,
    "aqi_value": 52,
    "aqi_category": "Moderate",
    "aqi_color": "#FFFF00",
    "channel_disagreement": false,
    "channel_a_status": "healthy",
    "channel_b_status": "healthy"
  }
]
```

### **Check Dual-Channel Data (Researchers Only)**
```bash
# Get detailed sensor readings with A/B channel data
curl -H "Authorization: Bearer YOUR_TOKEN" \
     "http://localhost:8000/api/v1/readings/sensor/SENSOR_UUID?start_time=2024-01-01T00:00:00Z&end_time=2024-01-31T23:59:59Z"
```

**Expected:** Detailed response with all dual-channel fields

---

## 🚨 **Step 10: Test Health Monitoring**

### **Verify Health Monitoring Works**
The system automatically monitors sensor health. To test, look for:

1. **Channel Disagreement**: If A/B channels differ by >25%
2. **Offline Detection**: If sensor hasn't reported in 15+ minutes
3. **Outlier Detection**: If reading deviates significantly from other sensors

### **Check Alerts**
```bash
curl -H "Authorization: Bearer YOUR_TOKEN" \
     "http://localhost:8000/api/v1/alerts/"
```

**Initially expected:** Empty array `[]` (no alerts yet)

### **Email Notifications**
If alerts are generated, check your email for notifications (may take a few minutes).

---

## 🎯 **Success Criteria - What Should Work**

### ✅ **API Server**
- Health endpoint responds
- Authentication works (login gets JWT token)
- Interactive docs available at /docs

### ✅ **Public Access**
- Anyone can view sensors without authentication
- Anyone can view latest readings
- Anyone can view historical data

### ✅ **Researcher Access**
- Login required for admin functions
- Can add/remove sensors from monitoring
- Can view alerts and detailed channel data

### ✅ **Data Collection**
- Polling worker fetches data every 5 minutes
- Dual-channel A/B data stored separately
- Averaged values calculated automatically
- AQI calculated and included

### ✅ **Health Monitoring**
- Channel disagreement detection working
- Sensor online/offline status tracking
- Email alerts sent when configured

### ✅ **Database Integration**
- All data persists between restarts
- Migration system working
- Proper indexes for performance

---

## 🐛 **Common Issues & Solutions**

### **Database Connection Failed**
```
sqlalchemy.exc.OperationalError: could not connect to server
```
**Solution:** Check PostgreSQL is running: `docker ps` or `pg_isready`

### **PurpleAir API Error**
```
HTTPException: 401 Unauthorized
```
**Solution:** Verify PURPLEAIR_API_KEY in .env file is correct

### **JWT Token Expired**
```
HTTPException: 403 Forbidden - Token expired
```
**Solution:** Login again to get new token (tokens expire after 24 hours)

### **Email Not Working**
```
SMTPAuthenticationError: Username and Password not accepted
```
**Solution:** Use Gmail App Password, not regular password

### **No Data Being Collected**
**Check:**
1. Polling worker is running (Terminal 2)
2. Sensor was added to monitoring list
3. PurpleAir API key is valid
4. Sensor exists and is online

---

## 🎉 **Next Steps After Success**

1. **Add more sensors** using the monitor-sensor endpoint
2. **Set up production database** (not local Docker)
3. **Configure production email** (SendGrid/AWS SES)
4. **Enable HTTPS** for production deployment
5. **Connect mobile app** to your API
6. **Set up monitoring/alerts** for the system itself

---

## 📞 **Getting Help**

**Check logs:**
```bash
# API server logs (Terminal 1)
# Polling worker logs (Terminal 2)

# Check database
docker exec -it [postgres-container] psql -U air_user -d air_db
```

**Verify configuration:**
```bash
# Test environment loading
cd backend
python -c "from app.core.config import settings; print('DB:', settings.database_url[:50])"
```

**Test individual components:**
```bash
# Test database connection only
python -c "from sqlalchemy import create_engine; create_engine('postgresql://air_user:air_password@127.0.0.1:5433/air_db').connect()"

# Test PurpleAir API
curl -H "X-API-Key: YOUR_API_KEY" "https://api.purpleair.com/v1/sensors/72171"
```

Your comprehensive air quality monitoring system should now be **fully operational with live data collection, health monitoring, dual-channel processing, and real-time alerts!** 🎊