"""
Time-bucket averaging for the graphs and the table.

Pure helpers (no database) so the rules are easy to test:
- which buckets exist and how long they are
- which bucket to use by default for a time range
- whether a range/bucket pair would return too many points
- how a bucket's AQI is derived (from the bucket's MEAN PM2.5, the same way
  PurpleAir's own 30/60-minute views do, never by averaging AQI values)
"""

from datetime import datetime, timedelta
from typing import Dict, Optional

from app.services.aqi import calculate_aqi_epa

# Never return more than this many points for one sensor.
MAX_POINTS_PER_SERIES = 1000

# Bucket name -> length. "raw" = every stored reading, "1d" = a local calendar
# day (handled specially so days follow daylight saving time).
BUCKETS: Dict[str, Optional[timedelta]] = {
    "raw": None,
    "5m": timedelta(minutes=5),
    "10m": timedelta(minutes=10),
    "30m": timedelta(minutes=30),
    "1h": timedelta(hours=1),
    "6h": timedelta(hours=6),
    "1d": timedelta(days=1),
}

# (longest range this bucket is the default for, bucket), shortest first.
# Chosen so every default stays under MAX_POINTS_PER_SERIES.
_DEFAULTS = [
    (timedelta(days=3), "raw"),          # one reading per ~5 min = <= 864 points
    (timedelta(days=6), "10m"),          # 864 points
    (timedelta(days=20), "30m"),         # 960 points
    (timedelta(days=41), "1h"),          # 984 points
]


def default_bucket(start: datetime, end: datetime) -> str:
    """The averaging that suits a time range (see _DEFAULTS)."""
    span = end - start
    for limit, name in _DEFAULTS:
        if span <= limit:
            return name
    return "1d"


def expected_points(start: datetime, end: datetime, bucket: str) -> Optional[int]:
    """Upper bound on points per series, or None for raw (unknown until queried)."""
    length = BUCKETS[bucket]
    if length is None:
        return None
    return int((end - start) / length) + 1


def coarsest_fitting_hint(start: datetime, end: datetime) -> str:
    """Name of the finest bucket that keeps [start, end] within the point cap."""
    for name in ("5m", "10m", "30m", "1h", "1d"):
        n = expected_points(start, end, name)
        if n is not None and n <= MAX_POINTS_PER_SERIES:
            return name
    return "1d"


def aqi_of_mean(mean_pm2_5: Optional[float]) -> Optional[int]:
    """EPA AQI for a bucket's mean PM2.5 (None when there is no PM2.5)."""
    if mean_pm2_5 is None:
        return None
    return calculate_aqi_epa(mean_pm2_5)[0]


def round_or_none(value: Optional[float], digits: int = 2) -> Optional[float]:
    return None if value is None else round(float(value), digits)
