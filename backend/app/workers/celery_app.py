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
    # Task name: 'poll_purpleair'
    "poll_purpleair": {
        # Task function to call
        "task": "app.workers.celery_app.poll_purpleair",
        # Schedule: every POLLING_INTERVAL_SECONDS
        "schedule": polling_interval,
        # BUG FIX: previously routed to a queue named "default" via
        # options={"queue": "default", ...}. `celery worker` with no `-Q`
        # flag only ever consumes the actual Celery default queue, which is
        # named "celery" — NOT "default". Every beat-scheduled task was
        # silently published into a queue nothing was listening to, so it
        # never ran, while ad-hoc `celery call` (which uses normal routing)
        # worked fine and masked the problem. There's only one task type
        # here, so no custom queue/priority is needed — just use the
        # worker's default queue.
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


@app.task(
    name="app.workers.celery_app.poll_purpleair",
    bind=True,
    max_retries=3,  # Retry up to 3 times on failure
)
def poll_purpleair(self):
    """
    Scheduled task that polls PurpleAir sensors and stores readings.
    
    CALLED BY: Celery Beat scheduler (every 5 minutes)
    
    EXECUTION:
    1. Celery Beat time triggers
    2. Task queued to Redis
    3. Celery Worker picks it up
    4. Calls this function
    5. Returns results
    6. Worker logs results
    
    RETRY LOGIC:
    - If task fails, Celery automatically retries (up to 3 times)
    - WHY: Network blips or temporary API issues are common
    - Backoff: Exponential (1min, then 2min, then 4min)
    
    ASYNC HANDLING:
    - This is a sync function (Celery task)
    - But it calls async code inside
    - Uses asyncio.run() to bridge sync/async gap
    
    RETURNS:
    {
        "success": 5,
        "failed": 0,
        "errors": [],
        "timestamp": "2026-01-09T14:35:00"
    }
    
    EXECUTION TIME: ~2-5 seconds for typical 5-10 sensors
    """
    import asyncio
    import logging

    from app.core.cache import cache
    from app.core.database import engine
    from app.workers.purpleair_poller import PurpleAirPoller

    logger = logging.getLogger(__name__)

    logger.info("🔄 Starting PurpleAir polling task...")

    async def _run() -> dict:
        # Everything async must start AND finish inside this one event loop,
        # because asyncio.run() gives every task a brand-new loop:
        # - the httpx client is closed here (closing it from a second
        #   asyncio.run() raised "Event loop is closed");
        # - the global SQLAlchemy engine's pool is disposed here. Otherwise the
        #   pooled asyncpg connections stay bound to this task's (soon dead)
        #   loop, and the NEXT task's first DB calls fail with
        #   "'NoneType' object has no attribute 'send'" — which is why the
        #   first 2 sensors of every poll cycle silently failed.
        poller = PurpleAirPoller()
        try:
            return await poller.poll_all_monitored_sensors()
        finally:
            await poller.close()
            # The Redis client is also bound to this task's event loop.
            await cache.close()
            await engine.dispose()

    try:
        # === Run Async Polling (single event loop for poll + cleanup) ===
        results = asyncio.run(_run())

        # === Log Results ===
        logger.info(
            f"✅ Polling complete: "
            f"{results['inserted']} inserted, {results['failed']} failed"
        )

        return results

    except Exception as e:
        # Celery automatic retry on exception
        logger.error(f"❌ Polling failed: {e}")

        # Use exponential backoff: wait 60s, 120s, 240s for retries
        retry_delay = 60 * (2 ** self.request.retries)

        raise self.retry(exc=e, countdown=retry_delay)


@app.task(name="app.workers.celery_app.run_maintenance")
def run_maintenance():
    """Daily housekeeping: delete readings older than DATA_RETENTION_DAYS."""
    import asyncio
    import logging

    from app.core.cache import cache
    from app.core.database import engine
    from app.workers.purpleair_poller import PurpleAirPoller

    logger = logging.getLogger(__name__)

    async def _run() -> int:
        poller = PurpleAirPoller()
        try:
            return await poller._cleanup_old_readings()
        finally:
            await poller.close()
            await cache.close()
            await engine.dispose()

    deleted = asyncio.run(_run())
    logger.info(f"Maintenance done: {deleted} expired readings deleted")
    return {"deleted_readings": deleted}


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
