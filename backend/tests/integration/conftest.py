"""
Tests against a real PostgreSQL database.

They run only when TEST_DATABASE_URL is set, for example:

    TEST_DATABASE_URL=postgresql+asyncpg://air_user:air_password@localhost:5433/air_test

The database is wiped and rebuilt with the Alembic migrations, so its name
must contain "test": these tests refuse to touch any other database.
Redis is not needed: rate limits use an in-memory stand-in, and emails are
captured instead of sent.
"""

import asyncio
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

import asyncpg
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core import mailer, rate_limit
from app.core.database import get_session, get_session_factory
from app.main import app

TEST_DATABASE_URL = os.getenv("TEST_DATABASE_URL", "")
BACKEND_DIR = Path(__file__).resolve().parents[2]

pytestmark = pytest.mark.integration


def pytest_collection_modifyitems(config, items):
    if TEST_DATABASE_URL:
        return
    skip = pytest.mark.skip(reason="TEST_DATABASE_URL is not set")
    for item in items:
        if "integration" in item.keywords:
            item.add_marker(skip)


def _plain_dsn(url: str) -> str:
    return url.replace("postgresql+asyncpg://", "postgresql://", 1)


def alembic(*args: str) -> subprocess.CompletedProcess:
    """Run an Alembic command against the test database."""
    env = {**os.environ, "DATABASE_URL": TEST_DATABASE_URL}
    return subprocess.run(
        [sys.executable, "-m", "alembic", *args],
        cwd=BACKEND_DIR, env=env, capture_output=True, text=True, check=True,
    )


@pytest.fixture(scope="session")
def migrated_database():
    """An empty database, migrated from nothing to the newest revision."""
    if not TEST_DATABASE_URL:
        pytest.skip("TEST_DATABASE_URL is not set")
    name = TEST_DATABASE_URL.rsplit("/", 1)[-1].split("?")[0]
    if "test" not in name:
        pytest.exit(f"Refusing to wipe database '{name}': its name must contain 'test'.", 2)

    async def wipe():
        conn = await asyncpg.connect(_plain_dsn(TEST_DATABASE_URL))
        try:
            await conn.execute("DROP SCHEMA public CASCADE; CREATE SCHEMA public;")
        finally:
            await conn.close()

    asyncio.run(wipe())
    alembic("upgrade", "head")
    return TEST_DATABASE_URL


TABLES = ("audit_log", "one_time_codes", "user_sessions", "users",
          "readings", "sensors", "poll_runs", "polling_boxes", "purpleair_keys", "app_settings",
          "system_heartbeats")


@pytest.fixture
async def engine(migrated_database):
    engine = create_async_engine(migrated_database, poolclass=NullPool)
    async with engine.begin() as conn:
        await conn.exec_driver_sql(f"TRUNCATE {', '.join(TABLES)} CASCADE")
    yield engine
    await engine.dispose()


@pytest.fixture
async def db(engine):
    """A session for arranging data and checking results directly."""
    async with async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)() as session:
        yield session


class Outbox(list):
    """Emails the app would have sent: (to, subject, body)."""

    def link_token(self, path: str) -> str:
        for _to, _subject, body in reversed(self):
            match = re.search(rf"/{path}\?token=([^\s]+)", body)
            if match:
                return unquote(match.group(1))
        raise AssertionError(f"No /{path} link was emailed")


@pytest.fixture
def outbox(monkeypatch) -> Outbox:
    sent = Outbox()

    async def capture(to, subject, body):
        sent.append((to, subject, body))

    monkeypatch.setattr(mailer, "send", capture)
    return sent


@pytest.fixture(autouse=True)
def memory_rate_limits(monkeypatch):
    """Same counting rule as Redis fixed windows, kept in memory per test."""
    counts: dict = {}

    async def hit(limit, value):
        key = (limit.name, value.lower())
        counts[key] = counts.get(key, 0) + 1
        return limit.window_seconds if counts[key] > limit.limit else None

    monkeypatch.setattr(rate_limit, "hit", hit)
    return counts


@pytest.fixture
async def client(engine, outbox):
    sessions = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)

    async def session_override():
        async with sessions() as session:
            yield session

    app.dependency_overrides[get_session] = session_override
    app.dependency_overrides[get_session_factory] = lambda: sessions
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver") as c:
        yield c
    app.dependency_overrides.pop(get_session, None)
    app.dependency_overrides.pop(get_session_factory, None)
