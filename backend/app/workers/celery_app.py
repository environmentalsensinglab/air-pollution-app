"""
Celery App & Task Registration

🎯 WHAT THIS IS:

Celery configuration and task registration for background job scheduling.

CELERY CONCEPTS:
- Celery App: The task queue broker
- Celery Beat: The scheduler (triggers tasks periodically)
- Worker: Runs the tasks
- Redis: Message broker (connects tasks to workers)

🎯 HOW IT WORKS:

1. Celery Beat (runs in separate process) → Every 5 minutes
2. Triggers: poll_purpleair() task
3. Task queued in Redis message broker
4. Celery Worker (runs in separate process) → Picks up task
5. Executes: purpleair_poller.poll_all_monitored_sensors()
6. Returns: Result stored briefly
7. Task completes

🎯 THREE PROCESSES:

a) Backend API (FastAPI):
   - Handles requests
   - Triggers tasks via API
   - Lives on port 8000
   Command: uvicorn app.main:app --reload

b) Celery Worker:
   - Executes background tasks
   - Polls PurpleAir API
   - Runs forever, waiting for tasks
   Command: celery -A app.workers.celery_app worker --loglevel=info

c) Celery Beat:
   - The scheduler
   - Triggers poll_purpleair() every 5 minutes
   - Runs in its own process
   Command: celery -A app.workers.celery_app beat --loglevel=info

🎯 CONFIGURATION CHOICES:

- Redis broker: Simple, reliable message queue
- Timezone UTC: Standard practice, prevents ambiguity
- Result backend: Redis also (optional, for task result tracking)
- Imports: Task functions imported here so Celery knows about them

🎯 SCHEDULE DEFINITION:

'poll_purpleair': {
    'task': 'app.workers.celery_app.poll_purpleair',
    'schedule': timedelta(minutes=POLLING_INTERVAL_SECONDS / 60),
}

WHY schedule defined here:
- Celery Beat reads this on startup
- Uses schedule to determine when to trigger tasks
- POLLING_INTERVAL_SECONDS comes from config.py (single source of truth)
"""

from celery import Celery
from celery.schedules import crontab
from datetime import timedelta

from app.core.config import settings
from app.core.purpleair_config import POLLING_INTERVAL_SECONDS

# === Initialize Celery App ===
# Broker/backend come from REDIS_URL (settings) so the same code works locally
# and on a real server — previously hardcoded to localhost.
app = Celery(
    "air_pollution_monitor",
    broker=settings.redis_url,
    backend=settings.redis_url,
)

# === Configure Celery ===
app.conf.update(
    # Timezone - always use UTC in production
    timezone="UTC",
    # Enable UTC conversion of timestamps
    enable_utc=True,
    # Task time limit (seconds) - kill stuck tasks
    task_time_limit=60 * 5,  # 5 minutes max per task
    # Task soft limit - graceful shutdown attempt
    task_soft_time_limit=60 * 4,  # 4 minutes warning
    # BUG FIX: Celery Beat's default scheduler (PersistentScheduler) persists
    # its "when did each task last run" state in a local shelve/dbm file
    # (celerybeat-schedule.dat/.bak/.dir). On Windows this file's locking is
    # unreliable — twice during development, beat silently hung on startup
    # (stuck on "beat: Starting...") or stopped firing after running for a
    # while, both traced back to this file. RedBeat stores the same state in
    # Redis instead (already running as the broker) using proper TTL'd locks,
    # which avoids this whole class of bug. Run beat with:
    #   celery -A app.workers.celery_app beat --scheduler redbeat.RedBeatScheduler --loglevel=info
    beat_scheduler="redbeat.RedBeatScheduler",
    redbeat_redis_url=settings.redis_url,
    # BUG FIX: with a single 300s-interval task, Celery's beat loop was
    # waking up (and renewing its RedBeat lock) only about once every 300s
    # by default — but redbeat_lock_timeout was set to 60s, so the lock
    # expired between renewals. RedBeat then crashed when it tried to update
    # schedule state without still holding the lock (beat fired once at
    # startup, then died a minute later). Fix: force beat to tick every 30s
    # regardless of task interval, and give the lock a timeout comfortably
    # longer than that tick interval so it's always renewed well before it
    # could expire.
    beat_max_loop_interval=30,
    redbeat_lock_timeout=90,
)

# === Define Schedule ===
# This tells Celery Beat when to trigger tasks

# WHY timedelta: Easy to read and modify
# POLLING_INTERVAL_SECONDS comes from config.py (centralized!)
polling_interval = timedelta(seconds=POLLING_INTERVAL_SECONDS)

app.conf.beat_schedule = {
    # Beat ticks every minute; each tick polls only the boxes that are due
    # (every box has its own next_poll_at), so adding a box needs no new
    # schedule. `expires` drops a tick that sat in the queue too long, so a
    # stalled worker does not wake up to a pile of stale ticks.
    "poll_due_boxes": {
        "task": "app.workers.celery_app.poll_due_boxes",
        "schedule": timedelta(seconds=60),
        "options": {"expires": 55},
    },
}

# Daily maintenance (retention cleanup) at 03:30 UTC.
app.conf.beat_schedule["maintenance"] = {
    "task": "app.workers.celery_app.run_maintenance",
    "schedule": crontab(hour=3, minute=30),
}

# ============================================================================
# Task Definitions
# ============================================================================


def _run_poll(force: bool) -> dict:
    """Run one polling pass inside a single event loop (see _run for why)."""
    import asyncio

    from app.core.cache import cache
    from app.core.database import engine
    from app.workers.purpleair_poller import PurpleAirPoller

    async def _run() -> dict:
        # Everything async must start AND finish inside this one event loop,
        # because asyncio.run() gives every task a brand-new loop: the httpx
        # client, the SQLAlchemy pool and the Redis client are all bound to it
        # and are closed here so the NEXT task starts clean.
        poller = PurpleAirPoller()
        try:
            return await poller.poll_due_boxes(force=force)
        finally:
            await poller.close()
            await cache.close()
            await engine.dispose()

    return asyncio.run(_run())


@app.task(
    name="app.workers.celery_app.poll_due_boxes",
    bind=True,
    max_retries=0,  # the next tick (60 s) is the retry
)
def poll_due_boxes(self):
    """Beat task: poll every active box whose next_poll_at has arrived."""
    import logging

    logger = logging.getLogger(__name__)
    results = _run_poll(force=False)
    if results["boxes"]:
        logger.info(
            f"Polled {results['boxes']} box(es): {results['inserted']} inserted, "
            f"{results['duplicates']} already stored, {results['failed']} failed"
        )
    return results


@app.task(name="app.workers.celery_app.poll_purpleair", bind=True, max_retries=0)
def poll_purpleair(self):
    """Manual task (`celery call ...poll_purpleair`): poll every active box now."""
    return _run_poll(force=True)


@app.task(name="app.workers.celery_app.run_maintenance")
def run_maintenance():
    """Daily housekeeping: expired readings, and account data past its keep time."""
    import asyncio
    import logging

    from app.core.cache import cache
    from app.core.database import AsyncSessionLocal, engine
    from app.services.maintenance import purge_account_data
    from app.workers.purpleair_poller import PurpleAirPoller

    logger = logging.getLogger(__name__)

    async def _run() -> dict:
        poller = PurpleAirPoller()
        try:
            readings = await poller._cleanup_old_readings()
            async with AsyncSessionLocal() as db:
                purged = await purge_account_data(db)
            return {"deleted_readings": readings, **purged}
        finally:
            await poller.close()
            await cache.close()
            await engine.dispose()

    result = asyncio.run(_run())
    logger.info(f"Maintenance done: {result}")
    return result


# ============================================================================
# Helper: Application Context for Async Tasks
# ============================================================================

# WHY: Celery workers need proper app context to access DB
# This runs when Celery worker starts up
@app.on_after_finalize.connect
def setup_periodic_tasks(sender, **kwargs):
    """Called when Celery worker starts up"""
    logger = __import__("logging").getLogger(__name__)
    logger.info("✅ Celery worker initialized")
    logger.info(f"✅ Polling interval: {POLLING_INTERVAL_SECONDS} seconds")
