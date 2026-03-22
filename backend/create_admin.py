#!/usr/bin/env python3
"""
Create initial researcher (admin) account for the air quality monitoring system.
Run this once after setting up the database.
"""

import asyncio
import sys
import os
from passlib.context import CryptContext
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.models.user import User
from app.core.config import settings

# Password hashing
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

async def create_admin_user():
    """Create the initial admin/researcher user."""

    # Get database connection
    engine = create_async_engine(settings.database_url, echo=True)
    async_session = async_sessionmaker(bind=engine, class_=AsyncSession)

    async with async_session() as session:
        try:
            # Check if admin already exists
            from sqlalchemy import select
            stmt = select(User).where(User.email == "admin@airquality.local")
            result = await session.execute(stmt)
            existing_admin = result.scalar_one_or_none()

            if existing_admin:
                print("✅ Admin user already exists!")
                print(f"   Email: {existing_admin.email}")
                print(f"   Role: {existing_admin.role}")
                return existing_admin

            # Create admin user
            hashed_password = pwd_context.hash("admin123")  # Change this password!

            admin_user = User(
                email="admin@airquality.local",
                full_name="Air Quality Admin",
                hashed_password=hashed_password,
                role="researcher",  # researcher = admin role
                is_active=True,
                email_verified=True
            )

            session.add(admin_user)
            await session.commit()
            await session.refresh(admin_user)

            print("🎉 Admin user created successfully!")
            print(f"   Email: {admin_user.email}")
            print(f"   Password: admin123")
            print(f"   Role: {admin_user.role}")
            print(f"   User ID: {admin_user.id}")
            print("\n⚠️  IMPORTANT: Change the password after first login!")

            return admin_user

        except Exception as e:
            print(f"❌ Error creating admin user: {e}")
            await session.rollback()
            raise
        finally:
            await engine.dispose()

if __name__ == "__main__":
    asyncio.run(create_admin_user())