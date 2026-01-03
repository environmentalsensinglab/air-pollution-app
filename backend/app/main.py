from fastapi import FastAPI
from app.core.database import engine, Base

app = FastAPI(title="Air Pollution API")

@app.on_event("startup")
async def startup():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    print("✅ DB connected")

@app.get("/health")
def health():
    return {"status": "ok"}
