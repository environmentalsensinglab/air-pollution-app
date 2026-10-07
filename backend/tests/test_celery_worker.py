"""
Regression tests for three polling bugs that each silently lost data:

1. beat_schedule routed tasks to a "default" queue no worker listened to.
2. RedBeat's lock expired between beat ticks and crashed beat.
3. The worker reused DB connections bound to a previous task's dead event
   loop, so the first sensors of every poll cycle failed.
"""

from unittest.mock import AsyncMock

import app.core.database as database
import app.workers.purpleair_poller as poller_module
from app.workers.celery_app import app as celery_app
from app.workers.celery_app import poll_purpleair


def test_beat_schedule_uses_the_default_worker_queue():
    entry = celery_app.conf.beat_schedule["poll_purpleair"]
    assert "queue" not in entry.get("options", {})


def test_redbeat_lock_outlives_beat_tick():
    assert celery_app.conf.beat_scheduler == "redbeat.RedBeatScheduler"
    assert celery_app.conf.redbeat_lock_timeout > celery_app.conf.beat_max_loop_interval


def test_task_closes_http_client_and_disposes_db_pool(monkeypatch):
    calls = []

    class FakePoller:
        async def poll_all_monitored_sensors(self):
            calls.append("poll")
            return {"inserted": 3, "failed": 0, "errors": []}

        async def close(self):
            calls.append("close")

    class FakeEngine:
        dispose = AsyncMock(side_effect=lambda: calls.append("dispose"))

    monkeypatch.setattr(poller_module, "PurpleAirPoller", FakePoller)
    monkeypatch.setattr(database, "engine", FakeEngine())

    # Two runs in one process, like a long-lived worker handling two polls.
    for _ in range(2):
        result = poll_purpleair.apply().get()
        assert result["inserted"] == 3

    assert calls == ["poll", "close", "dispose"] * 2
