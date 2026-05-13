#!/usr/bin/env python3
"""
Create initial researcher (admin) account for the air quality monitoring system.
Run this once after setting up the database.

IMPORTANT: Run database migrations FIRST:
  cd backend
  alembic upgrade head

THEN run this script:
  python create_admin.py
"""

import asyncio
import sys
import os
import getpass
from passlib.context import CryptContext
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy import select

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

from app.models.user import User
from app.core.config import settings

# Password hashing (use argon2 to avoid bcrypt/passlib version issues)
pwd_context = CryptContext(schemes=["argon2"], deprecated="auto")

async def create_admin_user():
    """Create the initial admin/researcher user."""

    # Get database connection
    engine = create_async_engine(settings.database_url, echo=False)
    async_session = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    try:
        async with async_session() as session:
            # Check if admin already exists
            stmt = select(User).where(User.email == "admin@airquality.local")
            result = await session.execute(stmt)
            existing_admin = result.scalar_one_or_none()

            if existing_admin:
                print("✅ Admin user already exists!")
                print(f"   Email: {existing_admin.email}")
                print(f"   Role: {existing_admin.role}")
                return existing_admin

            # Prompt for password
            print("\n📝 Creating admin user...")
            email = "admin@airquality.local"
            print(f"Email: {email}")

            while True:
                password = getpass.getpass("Enter admin password (min 8 chars): ")
                if len(password) < 8:
                    print("❌ Password too short! Minimum 8 characters required.")
                    continue
                confirm = getpass.getpass("Confirm password: ")
                if password != confirm:
                    print("❌ Passwords don't match!")
                    continue
                break

            # Create admin user
            hashed_password = pwd_context.hash(password)

            admin_user = User(
                email=email,
                full_name="Air Quality Admin",
                hashed_password=hashed_password,
                role="researcher",
                is_active=True
            )

            session.add(admin_user)
            await session.commit()
            await session.refresh(admin_user)

            print("\n✅ Admin user created successfully!")
            print(f"   Email: {admin_user.email}")
            print(f"   Role: {admin_user.role}")
            print(f"   User ID: {admin_user.id}")

            return admin_user

    except Exception as e:
        print(f"\n❌ Error creating admin user: {e}")
        print(f"\n⚠️  If you see 'UndefinedTableError', the database schema hasn't been initialized.")
        print("   Run this first: alembic upgrade head")
        raise
    finally:
        await engine.dispose()

if __name__ == "__main__":
    asyncio.run(create_admin_user())
