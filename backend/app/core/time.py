"""
One clock for the whole backend.

Every timestamp column is "timestamp with time zone", which the database
returns as an aware datetime. Comparing it with a naive datetime (what
datetime.utcnow() returns) raises TypeError, which is why logins used to fail.
Use now_utc() everywhere instead of datetime.utcnow().
"""

from datetime import datetime, timezone


def now_utc() -> datetime:
    """The current time in UTC, time-zone aware."""
    return datetime.now(timezone.utc)
