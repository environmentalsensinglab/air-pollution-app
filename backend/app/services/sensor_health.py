"""
Sensor Health / Anomaly Detection

Derives a single, user-facing health status for a sensor from the per-channel
status, channel disagreement, PurpleAir confidence, and data freshness.

STATUSES (most to least severe):
- "offline":  no usable data from either channel this cycle.
- "stale":    sensor is reporting, but its data is old (last_seen well behind
              the polling interval) -> shown but flagged, excluded from heatmap.
- "degraded": data present but suspect -- one channel down, channels disagree,
              or PurpleAir confidence is low.
- "ok":       both channels healthy, agreeing, fresh, high confidence.

These are intentionally coarse so the frontend can map them to a chip/marker
without knowing PurpleAir internals.
"""

from datetime import datetime, timezone
from typing import Optional, Tuple

# PurpleAir confidence below this is treated as degraded data quality (0-100).
CONFIDENCE_DEGRADED_THRESHOLD = 70

# Channel statuses that mean "no usable data from this channel".
_DEAD_STATUSES = (None, "missing", "offline")


def assess_sensor_health(
    *,
    channel_a_status: Optional[str],
    channel_b_status: Optional[str],
    channel_disagreement: bool,
    confidence: Optional[float],
    last_seen: Optional[int],
    polling_interval_seconds: float,
    channel_disagreement_percent: Optional[float] = None,
    now: Optional[datetime] = None,
) -> Tuple[str, Optional[str]]:
    """
    Return (health_status, health_reason).

    Args:
        channel_a_status / channel_b_status: "healthy" | "error" | "missing" | "offline"
        channel_disagreement: A/B differ beyond the disagreement threshold
        confidence: PurpleAir confidence 0-100 (None if not provided)
        last_seen: unix timestamp (seconds) of the sensor's last report
        polling_interval_seconds: our poll cadence; staleness is measured against it
        now: injectable for testing (defaults to UTC now)
    """
    now = now or datetime.now(timezone.utc)

    a_dead = channel_a_status in _DEAD_STATUSES
    b_dead = channel_b_status in _DEAD_STATUSES

    # --- Offline: nothing usable came back ---
    if a_dead and b_dead:
        return "offline", "No data from either channel"

    # --- Stale: reporting, but data is old (> 2x our polling interval) ---
    if last_seen is not None:
        age_seconds = now.timestamp() - last_seen
        if age_seconds > 2 * polling_interval_seconds:
            return "stale", f"Data is {int(age_seconds // 60)} min old"

    # --- Degraded: present but suspect ---
    reasons = []
    if a_dead:
        reasons.append("Channel A not reporting")
    if b_dead:
        reasons.append("Channel B not reporting")
    if channel_a_status == "error":
        reasons.append("Channel A out of range")
    if channel_b_status == "error":
        reasons.append("Channel B out of range")
    if channel_disagreement:
        if channel_disagreement_percent is not None:
            reasons.append(f"Channels A/B disagree ({channel_disagreement_percent:.0f}%)")
        else:
            reasons.append("Channels A/B disagree")
    if confidence is not None and confidence < CONFIDENCE_DEGRADED_THRESHOLD:
        reasons.append(f"Low confidence ({int(confidence)}%)")

    if reasons:
        return "degraded", "; ".join(reasons)

    return "ok", None
