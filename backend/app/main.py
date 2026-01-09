from fastapi import FastAPI
from app.core.database import engine, Base
from app.api.v1 import sensors as sensors_v1
from app.api.v1 import readings as readings_v1
from app.api.v1 import admin as admin_v1

# Import models so they're registered with Base.metadata
# WHY: Base.metadata.create_all() needs to know about all models
# WHAT: MonitoredSensor model must be imported for table creation
from app.models.monitored_sensor import MonitoredSensor

app = FastAPI(title="Air Pollution API")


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


@app.get("/health")
def health():
    return {"status": "ok"}
