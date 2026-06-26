"""
Standalone PurpleAir poller — runs the real polling loop WITHOUT Celery/Redis.

Why: Celery beat/worker can be finicky on Windows; if it isn't executing, the
app just serves stale DB rows and never calls PurpleAir (no API usage shows up).
This script runs the exact same `poll_all_monitored_sensors()` directly so you
get live data + visible API usage, and it auto-registers group members.

Usage (from backend/, with the venv active and Postgres up):
    python run_poller.py            # poll forever, every POLLING_INTERVAL
    python run_poller.py --once     # poll a single time and exit (good for testing)

It prints, each cycle: members fetched, readings inserted, failures, errors.
"""

import asyncio
import logging
import sys

from sqlalchemy import select

from app.core.database import AsyncSessionLocal
from app.core.purpleair_config import (
    POLLING_INTERVAL_SECONDS,
    PURPLEAIR_API_KEY,
    PURPLEAIR_MONITORING_GROUP_ID,
)
from app.models.sensor import Sensor
from app.workers.purpleair_poller import PurpleAirPoller

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
log = logging.getLogger("run_poller")


async def prune_stale_sensors(poller: PurpleAirPoller) -> None:
    """Delete DB sensors (and their readings) that are NOT in the live group —
    removes leftover seeded rows so the app shows only the real group members."""
    members = await poller._fetch_group_members()
    live = {int(m["sensor_index"]) for m in members if m.get("sensor_index")}
    if not live:
        log.warning("No live members returned; skipping prune (safety).")
        return
    async with AsyncSessionLocal() as session:
        rows = (await session.execute(select(Sensor))).scalars().all()
        stale = [s for s in rows if s.provider_sensor_id not in live]
        for s in stale:
            await session.delete(s)  # readings cascade-delete with the sensor
        await session.commit()
        log.info("Pruned %s stale sensors (kept %s live).", len(stale), len(live))


async def main(once: bool) -> None:
    # Surface config up front so misconfiguration is obvious.
    key = PURPLEAIR_API_KEY or ""
    log.info(
        "Config: group_id=%s, api_key=%s",
        PURPLEAIR_MONITORING_GROUP_ID,
        (key[:4] + "..." + key[-4:]) if len(key) >= 8 else "(missing!)",
    )
    if not PURPLEAIR_API_KEY or not PURPLEAIR_MONITORING_GROUP_ID:
        log.error("Missing PURPLEAIR_API_KEY or PURPLEAIR_GROUP_ID in backend/.env")
        return

    poller = PurpleAirPoller()
    try:
        if "--prune" in sys.argv:
            await prune_stale_sensors(poller)

        while True:
            log.info("=== Poll start ===")
            res = await poller.poll_all_monitored_sensors()
            log.info(
                "=== Poll done: inserted=%s failed=%s errors=%s ===",
                res.get("inserted"),
                res.get("failed"),
                res.get("errors")[:3],
            )
            if once:
                break
            await asyncio.sleep(POLLING_INTERVAL_SECONDS)
    finally:
        await poller.close()


if __name__ == "__main__":
    asyncio.run(main(once="--once" in sys.argv))
