from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import settings
from app.core.database import engine, Base
from app.api.v1 import sensors as sensors_v1
from app.api.v1 import readings as readings_v1
from app.api.v1 import admin as admin_v1
from app.api.v1 import health as health_v1

# Import models so they're registered with Base.metadata
# WHY: Base.metadata.create_all() needs to know about all models
# WHAT: MonitoredSensor model must be imported for table creation
from app.models.monitored_sensor import MonitoredSensor

app = FastAPI(
    title="Air Pollution Monitoring API",
    description="Real-time air quality data from PurpleAir sensors",
    version="1.0.0",
)

# =============================================================================
# CORS Middleware
# =============================================================================
# WHY: Web browsers block requests to different origins by default.
#      Flutter web (localhost:3000) calling API (localhost:8000) needs this.
# WHAT: Tells browsers "these origins are allowed to call my API"
# SECURITY: In production, restrict to your actual domains only

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,  # From .env or config.py defaults
    allow_credentials=settings.cors_allow_credentials,
    allow_methods=["*"],  # Allow all HTTP methods (GET, POST, etc.)
    allow_headers=["*"],  # Allow all headers
)


@app.on_event("startup")
async def startup():
    # This is for demo purposes. In a real app, use Alembic migrations.
    async with engine.begin() as conn:
        # await conn.run_sync(Base.metadata.drop_all) # Use with caution
        await conn.run_sync(Base.metadata.create_all)
    print("✅ DB Tables Created")


app.include_router(
    sensors_v1.router,
    prefix="/api/v1/sensors",
    tags=["Sensors"],
)

app.include_router(
    readings_v1.router,
    prefix="/api/v1/readings",
    tags=["Readings"],
)

app.include_router(
    admin_v1.router,
    tags=["Admin"],
)

# Include health and status endpoints (no prefix - at root level)
app.include_router(
    health_v1.router,
    tags=["Health"],
)
