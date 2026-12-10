"""
Database Configuration - Async SQLAlchemy Engine & Session Factory

This module provides the database connection infrastructure:
- Async engine with connection pooling (optimized for read-heavy workloads)
- Session factory for request-scoped database sessions
- Base class for all ORM models

CONNECTION POOLING EXPLAINED:
- pool_size: Number of persistent connections kept open
- max_overflow: Additional connections created when pool is exhausted
- pool_pre_ping: Tests connections before use (handles stale connections)
- pool_recycle: Closes connections after N seconds (prevents timeouts)

For your app (many users reading same data):
- 10 base connections handle normal load
- Up to 30 total connections (10 + 20 overflow) for spikes
- Pre-ping ensures connections are healthy
"""

from typing import AsyncGenerator
from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine
from sqlalchemy.orm import sessionmaker, declarative_base
from app.core.config import settings

# Create async engine with connection pooling
# WHY pool_pre_ping: Detects dead connections before using them
# WHY pool_recycle: PostgreSQL and proxies may close idle connections
engine = create_async_engine(
    settings.database_url,
    echo=False,  # Set to True for SQL query logging (noisy but useful for debugging)
    pool_pre_ping=True,  # Test connection health before checkout
    pool_size=settings.db_pool_size,  # Persistent connections (default: 10)
    max_overflow=settings.db_max_overflow,  # Extra connections when busy (default: 20)
    pool_recycle=1800,  # Recycle connections after 30 minutes
    pool_timeout=settings.db_pool_timeout,  # Wait time for available connection
)

# Session factory - creates new sessions for each request
# expire_on_commit=False: Objects remain usable after commit (for response serialization)
AsyncSessionLocal = sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
)

# Base class for all ORM models
Base = declarative_base()


async def get_session() -> AsyncGenerator[AsyncSession, None]:
    """
    FastAPI dependency that provides a database session for a single request.
    
    USAGE:
        @router.get("/sensors")
        async def get_sensors(session: AsyncSession = Depends(get_session)):
            ...
    
    The session is automatically closed after the request completes.
    """
    async with AsyncSessionLocal() as session:
        yield session


def get_session_factory():
    """
    FastAPI dependency: the session factory, for responses that keep reading
    from the database after the request handler has returned (streamed
    exports). Tests override it to point at their own database.
    """
    return AsyncSessionLocal
