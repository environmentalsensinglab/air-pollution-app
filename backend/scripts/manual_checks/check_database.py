#!/usr/bin/env python3
"""
Quick database connection test.
Run this to verify your database setup is working.
"""

import asyncio
import sys
import os

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy import text, select
from app.core.config import settings
from app.models.user import User

async def test_database():
    """Test database connection and basic queries."""

    print("Testing database connection...")
    engine = create_async_engine(settings.database_url)
    async_session = async_sessionmaker(bind=engine, class_=AsyncSession)

    try:
        async with async_session() as session:
            # Test 1: Basic connection
            result = await session.execute(text("SELECT version()"))
            version = result.scalar()
            print(f"[OK] Database connected: PostgreSQL {version}")

            # Test 2: Check tables exist
            table_query = text("""
                SELECT table_name
                FROM information_schema.tables
                WHERE table_schema = 'public'
                ORDER BY table_name
            """)
            result = await session.execute(table_query)
            tables = [row[0] for row in result.fetchall()]
            print(f"[OK] Found {len(tables)} tables: {', '.join(tables)}")

            # Test 3: Check admin user
            stmt = select(User).where(User.email == "admin@airquality.local")
            result = await session.execute(stmt)
            admin_user = result.scalar_one_or_none()

            if admin_user:
                print(f"[OK] Admin user found: {admin_user.email} (role: {admin_user.role})")
            else:
                print("[WARN] Admin user not found")

            print("\n[SUCCESS] Database test completed successfully!")

    except Exception as e:
        print(f"[ERROR] Database test failed: {e}")
        raise
    finally:
        await engine.dispose()

if __name__ == "__main__":
    asyncio.run(test_database())