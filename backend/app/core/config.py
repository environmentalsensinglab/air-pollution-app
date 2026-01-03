from pathlib import Path
from pydantic_settings import BaseSettings

BASE_DIR = Path(__file__).resolve().parents[2]  # backend/

class Settings(BaseSettings):
    database_url: str

    class Config:
        env_file = BASE_DIR / ".env"
        extra = "ignore"

settings = Settings()

# print("DATABASE_URL =", settings.database_url)
