from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import JSONResponse
from slowapi import _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import Response

from app.core.config import settings
from app.core.database import engine, Base
from app.core.security_middleware import SecurityMiddleware, rate_limiter
from app.api.v1 import sensors as sensors_v1
from app.api.v1 import readings as readings_v1
from app.api.v1 import admin as admin_v1
from app.api.v1 import health as health_v1
from app.api.v1 import auth as auth_v1
from app.api.v1 import map as map_v1

# Import ALL models so they're registered with Base.metadata
# WHY: Base.metadata.create_all() needs to know about all models
from app.models.monitored_sensor import MonitoredSensor
from app.models.sensor import Sensor
from app.models.reading import Reading
from app.models.user import User, UserSession
from app.models.alert import SensorAlert, EmailNotificationLog
from app.models.api_key import APIKeyVersion, KeyRotationRequest, KeyOperationLog

app = FastAPI(
    title="Air Quality Monitoring API",
    description="Real-time air quality monitoring with dual-channel sensor support, health monitoring, and researcher authentication",
    version="2.0.0",
    docs_url="/docs" if settings.debug else None,  # Disable docs in production
    redoc_url="/redoc" if settings.debug else None,
)

# =============================================================================
# CORS PREFLIGHT HANDLER MIDDLEWARE - Handle OPTIONS requests early
# =============================================================================
class CorsPreflight(BaseHTTPMiddleware):
    """
    Custom middleware to handle CORS preflight OPTIONS requests before
    they reach route handlers with validation.
    This prevents 400 errors on OPTIONS requests with query parameters.
    """
    async def dispatch(self, request: Request, call_next):
        if request.method == "OPTIONS":
            # Return 200 OK with CORS headers for any OPTIONS request
            return Response(
                status_code=200,
                headers={
                    "Access-Control-Allow-Origin": "*",
                    "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
                    "Access-Control-Allow-Headers": "Authorization, Content-Type, X-Requested-With",
                    "Access-Control-Max-Age": "3600",
                }
            )
        return await call_next(request)

app.add_middleware(CorsPreflight)

# Compress JSON responses over ~1KB (sensors-with-readings and history
# endpoints return arrays that compress well) — cheap latency/bandwidth win,
# especially over mobile connections.
app.add_middleware(GZipMiddleware, minimum_size=1000)

# =============================================================================
# SECURITY MIDDLEWARE (Order matters - apply from most specific to most general)
# =============================================================================

# 1. Trusted Host Middleware - Prevent Host header attacks
if settings.environment == "production":
    app.add_middleware(
        TrustedHostMiddleware,
        allowed_hosts=["your-domain.com", "api.your-domain.com"]  # TODO: Configure actual domains
    )

# 2. Security Middleware - Custom security features
# Skip on localhost/development for demo
if settings.environment == "production":
    app.add_middleware(SecurityMiddleware)

# 3. Rate Limiting
app.state.limiter = rate_limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

# 4. CORS Middleware - Must be last for proper header handling
# WHY: Web browsers block requests to different origins by default.
#      Flutter web (localhost:3000) calling API (localhost:8000) needs this.
# SECURITY: In production, restrict to your actual domains only
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,  # From .env or config.py defaults
    allow_credentials=settings.cors_allow_credentials,
    allow_methods=["GET", "POST", "PUT", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "X-Requested-With"],
    expose_headers=["X-RateLimit-Limit", "X-RateLimit-Remaining", "X-RateLimit-Reset"],
)


@app.on_event("startup")
async def startup():
    """
    Application startup initialization.

    IMPORTANT: This uses Base.metadata.create_all() for development.
    In production, use Alembic migrations instead.

    To migrate to Alembic (RECOMMENDED):
    1. Comment out the create_all line
    2. Run: cd backend && alembic upgrade head
    """
    async with engine.begin() as conn:
        # DEVELOPMENT ONLY - Use Alembic in production!
        # await conn.run_sync(Base.metadata.drop_all) # Use with EXTREME caution
        # await conn.run_sync(Base.metadata.create_all)  # Commented out - using Alembic migrations
        pass

    print("[OK] Using existing database schema from Alembic migration")


@app.on_event("shutdown")
async def shutdown():
    """Application shutdown cleanup"""
    print("[INFO] Application shutting down...")


# =============================================================================
# API ROUTE REGISTRATION
# =============================================================================

# Authentication endpoints (new)
app.include_router(
    auth_v1.router,
    prefix=f"{settings.api_v1_prefix}/auth",
    tags=["Authentication"],
)

# Sensor management
app.include_router(
    sensors_v1.router,
    prefix=f"{settings.api_v1_prefix}/sensors",
    tags=["Sensors"],
)

# Reading data access
app.include_router(
    readings_v1.router,
    prefix=f"{settings.api_v1_prefix}/readings",
    tags=["Readings"],
)

# Admin functions (will be protected with authentication)
app.include_router(
    admin_v1.router,
    prefix=f"{settings.api_v1_prefix}/admin",
    tags=["Admin"],
)

# Health and status endpoints (no prefix - at root level)
app.include_router(
    health_v1.router,
    tags=["Health"],
)

# Map and geographic queries
app.include_router(
    map_v1.router,
    prefix=f"{settings.api_v1_prefix}/map",
    tags=["Map"],
)


@app.get("/")
async def root():
    """API root endpoint"""
    return {
        "name": "Air Quality Monitoring API",
        "version": "2.0.0",
        "status": "operational",
        "features": {
            "dual_channel_monitoring": True,
            "health_monitoring": True,
            "email_alerts": True,
            "authentication": True,
            "rate_limiting": True,
            "api_key_management": True,
        },
        "documentation": "/docs" if settings.debug else "Contact administrator",
        "environment": settings.environment,
    }


# =============================================================================
# GLOBAL EXCEPTION HANDLERS
# =============================================================================

@app.exception_handler(500)
async def internal_server_error_handler(request, exc):
    """Handle internal server errors securely"""
    # Don't expose internal error details in production
    if settings.environment == "production":
        return JSONResponse(
            status_code=500,
            content={"detail": "Internal server error"}
        )
    else:
        # In development, show more details
        import traceback
        return JSONResponse(
            status_code=500,
            content={
                "detail": "Internal server error",
                "error": str(exc),
                "traceback": traceback.format_exc() if settings.debug else None
            }
        )
