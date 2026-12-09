#!/usr/bin/env python3
"""
Create the first administrator, or repair an administrator account.

Run the migrations first (cd backend && alembic upgrade head), then:

    python create_admin.py --email lab.account@gmail.com --name "Lab admin"

- New address: creates an admin account; you type the password twice (it is
  never shown or stored in plain text).
- Existing address: makes it an admin (if it isn't), unlocks it, and with
  --reset-password lets you set a new password.

Further accounts are invited from inside the app, not created here.
For development any address works (e.g. admin@example.com); later run this
again with the lab's real address and deactivate the placeholder.
"""

import argparse
import asyncio
import getpass
import os
import sys

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

sys.path.insert(0, os.path.dirname(__file__))

from app.core.config import settings  # noqa: E402
from app.core.security import hash_password, password_problem  # noqa: E402
from app.core.time import now_utc  # noqa: E402
from app.models.user import User  # noqa: E402
from app.services.accounts import audit, normalize_email  # noqa: E402

MESSAGES = {
    "too_short": f"Too short: at least {settings.password_min_length} characters.",
    "too_long": "Too long: at most 72 bytes.",
    "same_as_email": "The password can't be the email address.",
}


def ask_password(email: str) -> str:
    while True:
        password = getpass.getpass("New password: ")
        problem = password_problem(password, email)
        if problem:
            print(MESSAGES[problem])
            continue
        if password != getpass.getpass("Repeat it: "):
            print("The two passwords differ, try again.")
            continue
        return password


async def main(email: str, name: str, reset_password: bool) -> None:
    engine = create_async_engine(settings.database_url)
    Session = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)
    try:
        async with Session() as db:
            user = (await db.execute(select(User).where(User.email == email))).scalar_one_or_none()
            if user is None:
                user = User(
                    email=email,
                    full_name=name,
                    hashed_password=hash_password(ask_password(email)),
                    role="admin",
                    is_active=True,
                    created_at=now_utc(),
                    password_changed_at=now_utc(),
                    failed_login_attempts=0,
                )
                db.add(user)
                await db.flush()
                await audit(db, "admin_created_from_command_line", target_type="user", target_id=user.id, commit=False)
                await db.commit()
                print(f"Created administrator {email}.")
                return

            changes = []
            if user.role != "admin":
                user.role = "admin"
                changes.append("made admin")
            if user.deactivated_at is not None or not user.is_active:
                user.deactivated_at = None
                user.is_active = True
                changes.append("reactivated")
            if user.locked_until is not None or user.failed_login_attempts:
                user.locked_until = None
                user.failed_login_attempts = 0
                changes.append("unlocked")
            if reset_password or not user.has_password:
                user.hashed_password = hash_password(ask_password(email))
                user.password_changed_at = now_utc()
                user.must_change_password = False
                changes.append("password set")
            if changes:
                await audit(db, "admin_repaired_from_command_line", target_type="user", target_id=user.id,
                            details={"changes": changes}, commit=False)
                await db.commit()
                print(f"{email}: " + ", ".join(changes) + ".")
            else:
                print(f"{email} is already an active administrator. Use --reset-password to set a new password.")
    finally:
        await engine.dispose()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Create or repair an administrator account.")
    parser.add_argument("--email", required=True, help="The administrator's login address")
    parser.add_argument("--name", default="Administrator", help="Name shown in the app and in invitations")
    parser.add_argument("--reset-password", action="store_true", help="Set a new password for an existing account")
    args = parser.parse_args()
    asyncio.run(main(normalize_email(args.email), args.name.strip() or "Administrator", args.reset_password))
