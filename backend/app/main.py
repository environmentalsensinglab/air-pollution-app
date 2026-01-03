from fastapi import FastAPI
from app.core.database import engine, Base
from app.api.v1 import sensors as sensors_v1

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


@app.get("/health")
def health():
    return {"status": "ok"}
