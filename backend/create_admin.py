#!/usr/bin/env python3
"""
Create (or repair) the researcher/admin account.

IMPORTANT: Run database migrations FIRST:
  cd backend
  alembic upgrade head

THEN run this script:
  python create_admin.py

If the admin already exists but was created by an older version of this
script (argon2 hash, which login can't verify), you'll be prompted to set a
new password so the account becomes usable.
"""

import asyncio
import getpass
import os
import sys

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings
from app.core.security import SecurityService
from app.models.user import User

ADMIN_EMAIL = "admin@airquality.local"


def _prompt_password() -> str:
    while True:
        password = getpass.getpass("Enter admin password (8-72 chars): ")
        if len(password) < 8:
            print("❌ Password too short! Minimum 8 characters required.")
            continue
        # bcrypt only uses the first 72 bytes and newer versions reject longer input.
        if len(password.encode("utf-8")) > 72:
            print("❌ Password too long! Maximum 72 bytes.")
            continue
        if password != getpass.getpass("Confirm password: "):
            print("❌ Passwords don't match!")
            continue
        return password


async def create_admin_user():
    engine = create_async_engine(settings.database_url, echo=False)
    async_session = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    try:
        async with async_session() as session:
            result = await session.execute(select(User).where(User.email == ADMIN_EMAIL))
            admin = result.scalar_one_or_none()

            if admin:
                # Login verifies with bcrypt; bcrypt hashes start with "$2".
                if admin.hashed_password.startswith("$2"):
                    print(f"✅ Admin user already exists: {admin.email} (role: {admin.role})")
                    return admin
                print(f"⚠️  Admin {admin.email} exists but its password hash can't be "
                      "verified by login (created by an older version of this script).")
                print("   Set a new password to repair it.")
                admin.hashed_password = SecurityService.hash_password(_prompt_password())
                await session.commit()
                print("\n✅ Admin password reset — you can log in now.")
                return admin

            print(f"\n📝 Creating admin user {ADMIN_EMAIL}...")
            admin = User(
                email=ADMIN_EMAIL,
                full_name="Air Quality Admin",
                hashed_password=SecurityService.hash_password(_prompt_password()),
                role="researcher",
                is_active=True,
            )
            session.add(admin)
            await session.commit()
            await session.refresh(admin)

            print("\n✅ Admin user created successfully!")
            print(f"   Email: {admin.email}")
            print(f"   Role: {admin.role}")
            print(f"   User ID: {admin.id}")
            return admin

    except Exception as e:
        print(f"\n❌ Error creating admin user: {e}")
        print("\n⚠️  If you see 'UndefinedTableError', the database schema hasn't been initialized.")
        print("   Run this first: alembic upgrade head")
        raise
    finally:
        await engine.dispose()


if __name__ == "__main__":
    asyncio.run(create_admin_user())
