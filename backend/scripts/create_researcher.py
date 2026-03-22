#!/usr/bin/env python3
"""
Initial Researcher Account Creation Script

This script creates the first researcher account for the air quality monitoring system.
Run this after setting up the database and before starting the application.

USAGE:
    python scripts/create_researcher.py \\
        --email researcher@example.com \\
        --password securepass123 \\
        --name "Dr. Smith" \\
        --notification-email alerts@example.com

REQUIREMENTS:
    - Database must be running and accessible
    - Environment variables must be configured (.env file)
    - Database schema must be migrated (alembic upgrade head)
"""

import asyncio
import argparse
import sys
import os
from pathlib import Path

# Add the parent directory to the path so we can import from app
sys.path.insert(0, str(Path(__file__).parent.parent))

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session_factory
from app.core.config import settings
from app.core.security import SecurityService
from app.models.user import User


async def check_database_connection():
    """Test database connectivity before proceeding."""
    try:
        session_factory = get_session_factory()
        async with session_factory() as session:
            # Simple query to test connection
            result = await session.execute(select(1))
            result.scalar()
        print("✅ Database connection successful")
        return True
    except Exception as e:
        print(f"❌ Database connection failed: {e}")
        print("\nTroubleshooting:")
        print("1. Ensure PostgreSQL is running")
        print("2. Check DATABASE_URL in .env file")
        print("3. Run: alembic upgrade head")
        return False


async def check_existing_researcher(email: str) -> bool:
    """Check if a researcher with this email already exists."""
    session_factory = get_session_factory()
    async with session_factory() as session:
        stmt = select(User).where(User.email == email)
        result = await session.execute(stmt)
        existing_user = result.scalar_one_or_none()
        return existing_user is not None


async def create_researcher(
    email: str,
    password: str,
    full_name: str,
    notification_email: str = None
) -> bool:
    """Create a new researcher account."""
    try:
        # Check if user already exists
        if await check_existing_researcher(email):
            print(f"❌ Researcher with email {email} already exists!")
            return False

        # Create user account
        session_factory = get_session_factory()
        async with session_factory() as session:
            # Hash password
            hashed_password = SecurityService.hash_password(password)

            # Create user object
            user = User(
                email=email,
                hashed_password=hashed_password,
                full_name=full_name,
                role="researcher",
                notification_email=notification_email or email,
                is_active=True,
                email_verified=True,  # Auto-verify since this is admin creation
            )

            session.add(user)
            await session.commit()
            await session.refresh(user)

            print(f"✅ Researcher account created successfully!")
            print(f"   Email: {email}")
            print(f"   Name: {full_name}")
            print(f"   Role: researcher")
            print(f"   Notification Email: {notification_email or email}")
            print(f"   User ID: {user.id}")
            print()
            print("🔑 Login credentials:")
            print(f"   Email: {email}")
            print(f"   Password: {password}")
            print()
            print("🚀 Next steps:")
            print("1. Start the API server: uvicorn app.main:app --reload")
            print("2. Test login: POST /api/v1/auth/login")
            print("3. Add sensors: POST /api/v1/admin/monitor-sensor")

            return True

    except Exception as e:
        print(f"❌ Failed to create researcher account: {e}")
        return False


def validate_password(password: str) -> bool:
    """Validate password meets security requirements."""
    if len(password) < settings.password_min_length:
        print(f"❌ Password must be at least {settings.password_min_length} characters long")
        return False

    # Add more password complexity rules if needed
    if password.lower() in ['password', '123456', 'admin', 'password123']:
        print("❌ Password is too common. Please use a stronger password.")
        return False

    return True


def validate_email(email: str) -> bool:
    """Basic email validation."""
    if '@' not in email or '.' not in email:
        print("❌ Invalid email format")
        return False
    return True


def main():
    """Main application entry point."""
    parser = argparse.ArgumentParser(
        description="Create initial researcher account for air quality monitoring system",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    # Create researcher with all details
    python scripts/create_researcher.py \\
        --email researcher@example.com \\
        --password securepass123 \\
        --name "Dr. Jane Smith" \\
        --notification-email alerts@example.com

    # Create researcher with minimal details
    python scripts/create_researcher.py \\
        --email admin@company.com \\
        --password mypassword \\
        --name "System Admin"

Environment Requirements:
    - DATABASE_URL must be set in .env file
    - PostgreSQL must be running
    - Database schema must be migrated

Security Notes:
    - Password will be hashed with BCrypt before storage
    - Email will be marked as verified automatically
    - Account will have 'researcher' role with full permissions
        """
    )

    parser.add_argument(
        "--email",
        required=True,
        help="Email address for the researcher account (used for login)"
    )

    parser.add_argument(
        "--password",
        required=True,
        help=f"Password for the account (minimum {settings.password_min_length} characters)"
    )

    parser.add_argument(
        "--name",
        required=True,
        help="Full name of the researcher (for display purposes)"
    )

    parser.add_argument(
        "--notification-email",
        help="Email for receiving alerts (defaults to login email if not provided)"
    )

    args = parser.parse_args()

    print("🔬 Air Quality Monitoring System - Researcher Account Creation")
    print("=" * 60)

    # Validate inputs
    if not validate_email(args.email):
        sys.exit(1)

    if not validate_password(args.password):
        sys.exit(1)

    # Check environment
    if not settings.database_url or 'your-database-url' in settings.database_url:
        print("❌ DATABASE_URL not configured. Please set up your .env file.")
        sys.exit(1)

    # Run the account creation
    try:
        success = asyncio.run(create_account_workflow(
            email=args.email,
            password=args.password,
            full_name=args.name,
            notification_email=args.notification_email
        ))

        if success:
            print("\n🎉 Setup complete! You can now start the API server and login.")
            sys.exit(0)
        else:
            print("\n💥 Account creation failed. Please check the errors above.")
            sys.exit(1)

    except KeyboardInterrupt:
        print("\n\n⚠️  Account creation cancelled by user")
        sys.exit(1)
    except Exception as e:
        print(f"\n💥 Unexpected error: {e}")
        sys.exit(1)


async def create_account_workflow(
    email: str,
    password: str,
    full_name: str,
    notification_email: str = None
) -> bool:
    """Complete workflow for creating researcher account."""

    print("1. Testing database connection...")
    if not await check_database_connection():
        return False

    print("2. Checking for existing accounts...")
    if await check_existing_researcher(email):
        return False

    print("3. Creating researcher account...")
    return await create_researcher(email, password, full_name, notification_email)


if __name__ == "__main__":
    main()