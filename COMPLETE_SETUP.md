# 🚀 **Complete Pre-Setup Configuration Guide**

Everything you need to configure before running your first local test. This includes programmatic group creation and all essential settings.

---

## 📋 **Prerequisites Checklist**

**Before starting, ensure you have:**
- [ ] Python 3.11+ installed (`python --version`)
- [ ] Docker installed and running
- [ ] Git repository cloned
- [ ] PurpleAir developer account created
- [ ] Email account for notifications (Gmail recommended)

---

## 🔑 **Step 1: Get PurpleAir API Key**

### **Create Developer Account**
1. **Go to:** https://develop.purpleair.com/
2. **Create account** or login
3. **Navigate to:** API Keys section
4. **Generate:** New READ API key
5. **Copy key:** Format `12345678-ABCD-1234-EFGH-1234567890AB`

### **Verify API Key Works**
```bash
# Test your API key
curl -H "X-API-Key: YOUR_API_KEY" "https://api.purpleair.com/v1/keys"

# Expected response:
# {"api_version": "V1.0.11", "time_stamp": 1640995200, "api_key_type": "READ"}
```

---

## 🏗️ **Step 2: Infrastructure Setup**

### **Create Docker Services**
**Create `docker-compose.yml` in project root:**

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
    restart: unless-stopped

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    restart: unless-stopped
    command: redis-server --appendonly yes
    volumes:
      - redis_data:/data

volumes:
  postgres_data:
  redis_data:
```

### **Start Infrastructure**
```bash
cd c:/Users/yuval/App
docker-compose up -d

# Verify services started
docker-compose ps
# Should show both postgres and redis as "Up"
```

---

## 📊 **Step 3: Programmatic Group Creation**

### **Install httpx for Group Script**
```bash
cd backend
pip install httpx
```

### **Find Sensors to Monitor**
1. **Browse:** https://map.purpleair.com/
2. **Select sensors** in your area of interest
3. **Note sensor numbers** from URLs or popups (e.g., `72171`, `85436`)
4. **Choose 5-10 sensors** for initial testing

### **Create Group and Add Sensors**
```bash
cd backend

# Run the group setup script
python scripts/setup_purpleair_group.py \
    --api-key YOUR_API_KEY \
    --group-name "Air Quality Research" \
    --sensors 72171,85436,91234,77777,88888

# Expected output:
# ✅ API key validated. Type: READ
# ✅ Group created successfully!
#    Group ID: 12345
# ✅ Added sensor 72171 to group 12345
# ... (for each sensor)
# 🎉 Group setup complete!
#    Group ID: 12345
```

**Save the Group ID - you'll need it for .env configuration!**

### **Verify Group Created**
```bash
# List your groups
python scripts/setup_purpleair_group.py \
    --api-key YOUR_API_KEY \
    --list-only

# Or check via API
curl -H "X-API-Key: YOUR_API_KEY" "https://api.purpleair.com/v1/groups"
```

---

## ⚙️ **Step 4: Environment Configuration**

### **Create Environment File**
```bash
cd backend
cp .env.example .env
```

### **Edit .env File - REQUIRED CHANGES**

**Open `.env` in text editor and modify these lines:**

#### **🔐 Line 35 - Generate SECRET_KEY**
```bash
# Generate secure secret key
python -c "import secrets; print('SECRET_KEY=' + secrets.token_urlsafe(32))"
```
Copy the output and replace line 35 in .env:
```env
SECRET_KEY=kX4j6VvQm1FzN8pLsR3dUwY9nMc7gHtB5qE2fA1xZ6iO8uI4rT9
```

#### **🌐 Lines 51-55 - PurpleAir Configuration**
```env
# Replace with your actual values:
PURPLEAIR_API_KEY=12345678-ABCD-1234-EFGH-1234567890AB
PURPLEAIR_GROUP_ID=12345
```

#### **✉️ Lines 66-69 - Email Configuration**
```env
# Gmail config (replace with your details):
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=yourname@gmail.com
SMTP_PASSWORD=your-16-char-app-password
```

**Gmail App Password Setup:**
1. **Enable 2FA** on Gmail account
2. **Go to:** Google Account → Security → App passwords
3. **Generate:** App password for "Mail"
4. **Use the 16-character password** (not your Gmail password)

#### **🗄️ Line 19 - Database (Should be correct for Docker)**
```env
DATABASE_URL=postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db
```

#### **📊 Line 90 - Redis (Should be correct)**
```env
REDIS_URL=redis://localhost:6379/0
```

### **Verify Configuration**
```bash
# Test environment loading
cd backend
python -c "
from app.core.config import settings
print(f'✅ Database: {settings.database_url[:50]}...')
print(f'✅ PurpleAir key: {settings.purpleair_api_key[:8]}...')
print(f'✅ Group ID: {settings.purpleair_group_id}')
print(f'✅ SMTP: {settings.smtp_username}')
"
```

---

## 📦 **Step 5: Install Python Dependencies**

```bash
cd backend
pip install -r requirements.txt

# Verify critical packages installed
python -c "
import fastapi, sqlalchemy, alembic, celery, redis, passlib, cryptography, pandas
print('✅ All dependencies installed successfully')
"
```

---

## 🗄️ **Step 6: Database Migration**

```bash
cd backend

# Run migration to create all tables
alembic upgrade head

# Expected output:
# INFO [alembic.runtime.migration] Running upgrade -> 001_comprehensive_schema, Add dual-channel support...
```

**If you get connection errors:**
- Verify PostgreSQL is running: `docker ps`
- Check DATABASE_URL in .env matches Docker settings

---

## 👤 **Step 7: Create Researcher Account**

```bash
cd backend

# Create initial researcher account
python scripts/create_researcher.py \
    --email test@example.com \
    --password testpass123 \
    --name "Test Researcher" \
    --notification-email test@example.com

# Expected output:
# ✅ Researcher account created successfully!
#    Email: test@example.com
#    Role: researcher
```

**Save these login credentials - you'll need them for API authentication!**

---

## ✅ **Step 8: Pre-Test Verification**

### **Test Database Connection**
```bash
cd backend
python -c "
import asyncio
from app.core.database import get_session_factory
async def test_db():
    session_factory = get_session_factory()
    async with session_factory() as session:
        await session.execute('SELECT 1')
    print('✅ Database connection works')
asyncio.run(test_db())
"
```

### **Test PurpleAir API Access**
```bash
# Test API key and group access
curl -H "X-API-Key: YOUR_API_KEY" "https://api.purpleair.com/v1/groups/YOUR_GROUP_ID/members"

# Should return JSON with your sensors
```

### **Test Email Configuration**
```bash
cd backend
python -c "
import smtplib
from email.mime.text import MimeText
from app.core.config import settings

try:
    server = smtplib.SMTP(settings.smtp_host, settings.smtp_port)
    server.starttls()
    server.login(settings.smtp_username, settings.smtp_password)
    server.quit()
    print('✅ Email configuration works')
except Exception as e:
    print(f'❌ Email error: {e}')
"
```

### **Test Import Resolution**
```bash
cd backend
python -c "
from app.models.alert import SensorAlert
from app.services.api_key_management import APIKeyManagementService
from passlib.context import CryptContext
from jose import jwt
print('✅ All imports working!')
"
```

---

## 🎯 **Configuration Summary**

**After completing all steps, verify you have:**

### ✅ **Infrastructure**
- [ ] PostgreSQL running on port 5433
- [ ] Redis running on port 6379
- [ ] Both services accessible

### ✅ **PurpleAir Setup**
- [ ] API key obtained and tested
- [ ] Group created programmatically
- [ ] 5-10 sensors added to group
- [ ] Group ID noted and saved

### ✅ **Environment Configuration**
- [ ] `.env` file created from template
- [ ] `SECRET_KEY` generated and set
- [ ] `PURPLEAIR_API_KEY` and `PURPLEAIR_GROUP_ID` configured
- [ ] Email SMTP settings configured and tested
- [ ] Database and Redis URLs configured

### ✅ **Application Setup**
- [ ] Python dependencies installed
- [ ] Database migration completed
- [ ] Researcher account created
- [ ] All imports resolve correctly

### ✅ **Testing Prerequisites**
- [ ] Database connection verified
- [ ] PurpleAir API access confirmed
- [ ] Email configuration tested
- [ ] Group members endpoint returns data

---

## 🚀 **Ready for Test Run!**

**Your system is now fully configured with:**
- **Programmatically created PurpleAir group** with sensors
- **Complete database schema** with dual-channel support
- **Authentication system** ready for researcher login
- **Email notifications** configured for alerts
- **All security features** enabled

**Next step:** Follow the `FIRST_TEST_RUN.md` guide to start your system and see real data flowing!

**Expected result:** Within 5 minutes of starting the polling worker, you'll see dual-channel sensor data being collected, health monitoring active, and AQI calculations completed automatically. 🎉

---

## 🔧 **Group Management Commands Reference**

**For future group management:**

```bash
# Add more sensors to existing group
python scripts/setup_purpleair_group.py \
    --api-key YOUR_API_KEY \
    --group-id 12345 \
    --sensors 99999,88888

# List all your groups
python scripts/setup_purpleair_group.py \
    --api-key YOUR_API_KEY \
    --list-only

# Check group members via API
curl -H "X-API-Key: YOUR_API_KEY" "https://api.purpleair.com/v1/groups/12345/members"
```

Your air quality monitoring system is now ready for its first live test run! 🎯