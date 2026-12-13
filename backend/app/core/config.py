"""
Application Configuration - Central Environment Settings

This file loads ALL environment variables using Pydantic Settings.
All secrets and environment-specific values should be in .env file.

WHAT GOES HERE:
- Database connection strings
- Redis connection strings  
- CORS allowed origins
- Any value that changes between dev/staging/production

WHAT GOES IN purpleair_config.py:
- PurpleAir-specific parameters (polling interval, fields, retention)
- Values that researchers/developers might tune
- API behavior settings (not secrets)

USAGE:
    from app.core.config import settings
    print(settings.database_url)
"""

from pathlib import Path
from typing import List
from pydantic_settings import BaseSettings
from pydantic import Field, field_validator, model_validator

BASE_DIR = Path(__file__).resolve().parents[2]  # backend/

_DEFAULT_SECRET_KEY = "change-this-secret-key-in-production-use-32-or-more-random-chars"


class Settings(BaseSettings):
    """
    Application settings loaded from environment variables.
    
    All values can be overridden via .env file or environment variables.
    Environment variables take precedence over .env file.
    """
    
    # === Database ===
    database_url: str = Field(
        default="postgresql+asyncpg://air_user:air_password@127.0.0.1:5433/air_db",
        description="PostgreSQL connection string (async)"
    )
    
    # Database connection pool settings (for read-heavy workloads)
    db_pool_size: int = Field(
        default=10,
        description="Number of persistent connections to keep in pool"
    )
    db_max_overflow: int = Field(
        default=20,
        description="Max additional connections when pool is exhausted"
    )
    db_pool_timeout: int = Field(
        default=30,
        description="Seconds to wait for available connection before error"
    )
    
    # === Redis ===
    redis_url: str = Field(
        default="redis://localhost:6379/0",
        description="Redis connection string for Celery and caching"
    )
    
    # Cache TTL (seconds) - matches polling interval
    cache_ttl_seconds: int = Field(
        default=300,  # 5 minutes
        description="How long to cache sensor data (should match polling interval)"
    )
    
    # === CORS (Cross-Origin Resource Sharing) ===
    # Required for web browsers to call the API
    cors_origins: List[str] = Field(
        default=[
            "http://localhost:3000",      # Flutter web dev
            "http://localhost:8080",      # Alternative dev port
            "http://127.0.0.1:3000",
            "http://127.0.0.1:8080",
        ],
        description="Allowed origins for CORS (add production domains here)"
    )
    cors_allow_credentials: bool = Field(
        default=True,
        description="Allow cookies/auth headers in CORS requests"
    )
    
    # === Security & Authentication ===
    secret_key: str = Field(
        default=_DEFAULT_SECRET_KEY,
        description="Secret key for JWT token signing (MUST be changed in production!)"
    )

    allowed_hosts: List[str] = Field(
        default=["*"],
        description="Host headers accepted in production (e.g. [\"api.example.com\"])"
    )

    # === Accounts ===
    access_token_expire_hours: int = Field(
        default=12,
        description="How long a login lasts, in hours"
    )
    password_min_length: int = Field(
        default=10,
        description="Minimum password length (bcrypt uses at most 72 bytes)"
    )
    max_failed_login_attempts: int = Field(
        default=5,
        description="Wrong passwords in a row before the account is locked"
    )
    account_lockout_minutes: int = Field(
        default=30,
        description="How long a locked account stays locked"
    )
    invite_expire_hours: int = Field(
        default=72,
        description="How long an invitation link works"
    )
    password_reset_expire_minutes: int = Field(
        default=60,
        description="How long a password-reset link works"
    )
    audit_retention_days: int = Field(
        default=365,
        description="How long account and administrator actions are kept in the audit log"
    )
    public_app_url: str = Field(
        default="http://localhost:8080",
        description="Address of the web app, used in the links sent by email"
    )
    organization_name: str = Field(
        default="the Air Quality Monitor team",
        description="Who runs the service; credited in research exports"
    )

    # === Email (invitations, password resets) ===
    email_backend: str = Field(
        default="console",
        pattern="^(console|smtp)$",
        description="console = print emails in the API log (development); smtp = send them"
    )
    smtp_host: str = Field(default="smtp.gmail.com", description="SMTP server")
    smtp_port: int = Field(default=587, description="SMTP port; 587 uses STARTTLS (25 and 465 are often blocked)")
    smtp_username: str = Field(default="", description="SMTP user (the lab Gmail address)")
    smtp_password: str = Field(default="", description="SMTP password (a Gmail App Password)")
    smtp_from_email: str = Field(default="", description="Sender address (defaults to SMTP_USERNAME)")
    smtp_from_name: str = Field(default="Air Quality Monitor", description="Sender display name")

    # === Place search (MapTiler Geocoding) ===
    maptiler_server_key: str = Field(
        default="",
        description="MapTiler key used by the server for place search suggestions. "
                    "Keep it separate from the web/app key used for map tiles and never ship it to clients."
    )
    search_bbox: str = Field(
        default="34.2,29.4,35.95,33.4",
        description="Area place search is limited to: west,south,east,north in degrees "
                    "(default: Israel and its surroundings)"
    )

    @field_validator("search_bbox")
    @classmethod
    def _valid_search_bbox(cls, value: str) -> str:
        try:
            west, south, east, north = (float(v) for v in value.split(","))
        except ValueError:
            raise ValueError("SEARCH_BBOX must be four numbers: west,south,east,north")
        if not (-180 <= west < east <= 180 and -90 <= south < north <= 90):
            raise ValueError("SEARCH_BBOX must be west,south,east,north with west < east and south < north")
        return ",".join(str(v) for v in (west, south, east, north))

    # === PurpleAir API Configuration ===
    purpleair_api_key: str = Field(
        default="your-purpleair-api-key-here",
        description="PurpleAir API key (read access) from https://develop.purpleair.com/"
    )

    # Encrypts the PurpleAir keys an administrator adds in the app (Fernet).
    # Several comma-separated keys rotate it: the first encrypts, all decrypt.
    # Generate one with:
    #   python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
    data_encryption_keys: str = Field(
        default="",
        description="Fernet key(s) for stored PurpleAir keys, comma-separated; first one encrypts",
    )


    # === API Settings ===
    api_v1_prefix: str = Field(
        default="/api/v1",
        description="API version prefix for all routes"
    )
    
    # === Environment ===
    environment: str = Field(
        default="development",
        description="Current environment: development, staging, production"
    )
    debug: bool = Field(
        default=True,
        description="Enable debug mode (detailed errors, auto-reload)"
    )

    class Config:
        env_file = BASE_DIR / ".env"
        env_file_encoding = "utf-8"
        extra = "ignore"  # Ignore extra env vars not defined here
        # Allow both DATABASE_URL and database_url in .env
        case_sensitive = False

    @model_validator(mode="after")
    def _refuse_insecure_production(self):
        """Fail fast instead of silently running production with dev defaults."""
        if self.environment != "production":
            return self
        problems = []
        if self.debug:
            problems.append("DEBUG must be false")
        if self.secret_key == _DEFAULT_SECRET_KEY or len(self.secret_key) < 32:
            problems.append("SECRET_KEY must be set to a random 32+ char value")
        if "*" in self.cors_origins:
            problems.append("CORS_ORIGINS must list your real web origins, not \"*\"")
        if "*" in self.allowed_hosts:
            problems.append("ALLOWED_HOSTS must list your real API hostnames")
        if self.email_backend == "smtp" and not (self.smtp_username and self.smtp_password):
            problems.append("EMAIL_BACKEND=smtp needs SMTP_USERNAME and SMTP_PASSWORD")
        if not self.public_app_url.startswith("https://"):
            problems.append("PUBLIC_APP_URL must be the https:// address of the web app")
        if problems:
            raise ValueError("Refusing to start in production: " + "; ".join(problems))
        return self

    @property
    def SECRET_KEY(self) -> str:
        """Alias for secret_key to match JWT library expectations"""
        return self.secret_key


settings = Settings()

