"""
Sensor Health / Anomaly Detection

Derives a single, user-facing health status for a sensor from the per-channel
status, channel disagreement, PurpleAir confidence, and data freshness.

STATUSES (most to least severe):
- "offline":  no usable data from either channel this cycle.
- "unreliable": the sensor is reporting but its data should not be trusted
              (both channels downgraded, a dead laser, or very low confidence
              with no channel flagged) -> gray, excluded from the heatmap.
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

# Unreliable thresholds (see assess_sensor_health).
UNRELIABLE_CONFIDENCE_THRESHOLD = 20      # U3: both channels fine, confidence below this
DEAD_LASER_PM25_THRESHOLD = 0.5           # U2: only channel left reads below this ug/m3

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
    channel_flags: Optional[int] = None,
    usable_pm2_5: Optional[float] = None,
    usable_count_0_3: Optional[float] = None,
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
        channel_flags: PurpleAir bitmask: 0 ok, 1 A downgraded, 2 B downgraded, 3 both
        usable_pm2_5: PM2.5 of the channel(s) not downgraded (None if none)
        usable_count_0_3: 0.3 um particle count of that channel (None if unknown)
        now: injectable for testing (defaults to UTC now)
    """
    now = now or datetime.now(timezone.utc)

    a_dead = channel_a_status in _DEAD_STATUSES
    b_dead = channel_b_status in _DEAD_STATUSES

    # --- Offline: nothing usable came back ---
    if a_dead and b_dead:
        return "offline", "No data from either channel"

    # --- Unreliable: reporting, but the data should not be trusted ---
    # U1: PurpleAir downgraded both channels.
    if channel_flags == 3:
        return "unreliable", "Both channels flagged by PurpleAir"
    # U2: only one usable channel left and it looks dead (no particles at all).
    one_channel_left = a_dead != b_dead or channel_flags in (1, 2)
    if one_channel_left:
        if usable_pm2_5 is not None and usable_pm2_5 < DEAD_LASER_PM25_THRESHOLD:
            return "unreliable", "Remaining channel reads near zero"
        if usable_count_0_3 is not None and usable_count_0_3 == 0:
            return "unreliable", "Remaining channel counts no particles"
    # U3: nothing is flagged but PurpleAir itself has almost no confidence.
    if (
        channel_flags == 0
        and not a_dead and not b_dead
        and channel_a_status == "healthy" and channel_b_status == "healthy"
        and confidence is not None and confidence < UNRELIABLE_CONFIDENCE_THRESHOLD
    ):
        return "unreliable", f"Very low confidence ({int(confidence)}%)"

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
        # U4: a sensor that is already suspect AND reads about zero is a dead
        # sensor, not clean air: treat it as unreliable (gray on the map).
        if usable_pm2_5 is not None and usable_pm2_5 < DEAD_LASER_PM25_THRESHOLD:
            return "unreliable", "; ".join(reasons) + "; reads near zero"
        return "degraded", "; ".join(reasons)

    return "ok", None
