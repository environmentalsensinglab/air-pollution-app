"""
Regression tests for three polling bugs that each silently lost data:

1. beat_schedule routed tasks to a "default" queue no worker listened to.
2. RedBeat's lock expired between beat ticks and crashed beat.
3. The worker reused DB connections bound to a previous task's dead event
   loop, so the first sensors of every poll cycle failed.
"""

from unittest.mock import AsyncMock

import app.core.cache as cache_module
import app.core.database as database
import app.workers.purpleair_poller as poller_module
from app.workers.celery_app import app as celery_app
from app.workers.celery_app import poll_due_boxes, poll_purpleair


def test_beat_schedule_uses_the_default_worker_queue():
    entry = celery_app.conf.beat_schedule["poll_due_boxes"]
    assert "queue" not in entry.get("options", {})


def test_beat_ticks_every_minute_and_drops_stale_ticks():
    entry = celery_app.conf.beat_schedule["poll_due_boxes"]
    assert entry["schedule"].total_seconds() == 60
    assert entry["options"]["expires"] < 60
    assert entry["task"] == "app.workers.celery_app.poll_due_boxes"


def test_redbeat_lock_outlives_beat_tick():
    assert celery_app.conf.beat_scheduler == "redbeat.RedBeatScheduler"
    assert celery_app.conf.redbeat_lock_timeout > celery_app.conf.beat_max_loop_interval


def test_task_closes_http_client_and_disposes_db_pool(monkeypatch):
    calls = []

    class FakePoller:
        async def poll_due_boxes(self, force=False):
            calls.append("poll")
            return {"boxes": 1, "inserted": 3, "duplicates": 0, "failed": 0, "errors": []}

        async def close(self):
            calls.append("close")

    class FakeCache:
        async def close(self):
            calls.append("cache")

    class FakeEngine:
        dispose = AsyncMock(side_effect=lambda: calls.append("dispose"))

    monkeypatch.setattr(poller_module, "PurpleAirPoller", FakePoller)
    monkeypatch.setattr(database, "engine", FakeEngine())
    monkeypatch.setattr(cache_module, "cache", FakeCache())

    # Two runs in one process, like a long-lived worker handling two polls.
    for _ in range(2):
        result = poll_due_boxes.apply().get()
        assert result["inserted"] == 3

    # Everything bound to the task's event loop is closed after every run.
    assert calls == ["poll", "close", "cache", "dispose"] * 2


def test_manual_task_polls_every_box_regardless_of_schedule(monkeypatch):
    seen = []

    class FakePoller:
        async def poll_due_boxes(self, force=False):
            seen.append(force)
            return {"boxes": 2, "inserted": 0, "duplicates": 0, "failed": 0, "errors": []}

        async def close(self):
            pass

    class FakeCache:
        async def close(self):
            pass

    class FakeEngine:
        dispose = AsyncMock()

    monkeypatch.setattr(poller_module, "PurpleAirPoller", FakePoller)
    monkeypatch.setattr(database, "engine", FakeEngine())
    monkeypatch.setattr(cache_module, "cache", FakeCache())
    poll_purpleair.apply().get()
    poll_due_boxes.apply().get()
    assert seen == [True, False]
