from uuid import UUID
from datetime import datetime, timedelta, timezone
from typing import Sequence, Optional
from zoneinfo import ZoneInfo

from sqlalchemy import literal, select, func, text
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.purpleair_config import POLLING_INTERVAL_SECONDS
from app.models.reading import Reading
from app.schemas.reading import ReadingCreate
from app.services.aggregation import BUCKETS
from app.services.aqi import calculate_aqi_epa
from app.services.sensor_health import evaluate_health


# Pagination constants
DEFAULT_LIMIT = 100
MAX_LIMIT = 1000

# A "latest" reading older than this is shown as stale: at least 15 minutes
# (PurpleAir reports every ~2 min), or 3 polls if polling is slower than that.
STALE_AFTER = timedelta(seconds=max(15 * 60, 3 * POLLING_INTERVAL_SECONDS))
# A sensor whose newest reading is older than this is treated as gone (offline
# for a day, or no longer inside the monitored area) and hidden from the list.
HIDE_AFTER = timedelta(hours=24)


def _aqi_of(pm2_5):
    """EPA AQI for a PM2.5 value, or None."""
    return None if pm2_5 is None else calculate_aqi_epa(pm2_5)[0]


def _health_reasons(reading: Reading, status: str, stored_reason: Optional[str]) -> list:
    """
    Structured reasons for a non-ok status, for the app to translate. They are
    re-derived from the stored channel values with the same rules the poller
    used; if that disagrees with the stored status (rows from older rules), fall
    back to the stored English text so nothing is lost.
    """
    if status == "ok":
        return []
    flags = reading.channel_flags
    if flags == 1:
        usable_pm, usable_count = reading.pm2_5_atm_b, reading.pm0_3_um_count_b
    elif flags == 2:
        usable_pm, usable_count = reading.pm2_5_atm_a, reading.pm0_3_um_count_a
    else:
        usable_pm, usable_count = reading.pm2_5, reading.pm0_3_um_count
    derived, reasons = evaluate_health(
        channel_a_status=reading.channel_a_status,
        channel_b_status=reading.channel_b_status,
        channel_disagreement=bool(reading.channel_disagreement),
        channel_disagreement_percent=reading.channel_disagreement_percent,
        confidence=reading.confidence,
        last_seen=None,
        polling_interval_seconds=POLLING_INTERVAL_SECONDS,
        channel_flags=flags,
        usable_pm2_5=usable_pm,
        usable_count_0_3=usable_count,
    )
    if derived == status and reasons:
        return [r.as_dict() for r in reasons]
    return [{"code": "text", "text": stored_reason}] if stored_reason else []


# Fields anyone may see. A/B channel values and EPA-corrected PM2.5 are public
# by the owner's decision; the remaining diagnostics (CF=1, housing
# temperature and humidity, per-channel temperature and humidity, channel
# statuses, confidence, flags) are for researchers (full=True).
PUBLIC_READING_FIELDS = frozenset({
    "id", "sensor_id", "timestamp",
    "pm2_5", "aqi_10min", "pm2_5_a", "pm2_5_b", "pm2_5_10min", "pm2_5_corrected",
    "pm10_0", "pm10_0_a", "pm10_0_b", "pm1_0",
    "temperature_c", "humidity", "pressure",
    "aqi_value", "aqi_category", "aqi_color",
    "health_status", "health_reason", "health_reasons",
})


def serialize_reading(reading: Reading, *, check_age: bool = True, full: bool = False) -> dict:
    """
    Serialize a Reading ORM row into the JSON shape the Flutter app consumes.

    Single source of truth for every endpoint that embeds a reading. By default
    only PUBLIC_READING_FIELDS are returned; full=True adds the researcher
    diagnostics.

    health_status is re-evaluated against the reading's age: health is
    computed at insert time, so a sensor that stopped reporting would
    otherwise keep showing its last value as if it were current. History rows
    pass check_age=False: their status is as of their own timestamp.
    """
    if reading is None:
        return None
    health_status, health_reason = reading.health_status, reading.health_reason
    age = datetime.now(timezone.utc) - reading.timestamp
    # Stale only outranks "ok"/"degraded": offline and unreliable stay as they are.
    reasons = None
    if check_age and age > STALE_AFTER and health_status not in ("offline", "unreliable"):
        health_status = "stale"
        minutes = int(age.total_seconds() // 60)
        health_reason = f"No update for {minutes} min"
        reasons = [{"code": "stale", "minutes": minutes}]
    if reasons is None:
        reasons = _health_reasons(reading, health_status, health_reason)
    data = {
        "id": str(reading.id),
        "sensor_id": str(reading.sensor_id),
        "timestamp": reading.timestamp.isoformat(),
        # PM2.5 / AQI headline = the latest real-time reading ("Now" in
        # PurpleAir's sensor popup). The 10-minute average is served alongside
        # (PurpleAir's default map averaging), with its own AQI.
        "pm2_5": reading.pm2_5 if reading.pm2_5 is not None else reading.pm2_5_10min,
        "aqi_10min": _aqi_of(reading.pm2_5_10min),
        "pm2_5_a": reading.pm2_5_atm_a,
        "pm2_5_b": reading.pm2_5_atm_b,
        "pm2_5_atm": reading.pm2_5,
        "pm2_5_10min": reading.pm2_5_10min,
        "pm2_5_cf_1": reading.pm2_5_cf_1,
        "pm2_5_corrected": reading.pm2_5_corrected,
        # PM10 / PM1
        "pm10_0": reading.pm10_0,
        "pm10_0_a": reading.pm10_0_atm_a,
        "pm10_0_b": reading.pm10_0_atm_b,
        "pm1_0": reading.pm1_0,
        # Weather. temperature_c / humidity are the ESTIMATED AMBIENT values
        # (the raw readings are taken inside the sensor housing and run warm
        # and dry); the housing values are kept as *_raw.
        "temperature_c": reading.temperature_est_c,
        "temperature_c_raw": reading.temperature_c,
        "temperature_a": reading.temperature_a,
        "temperature_b": reading.temperature_b,
        "humidity": reading.humidity_est,
        "humidity_raw": reading.humidity,
        "humidity_a": reading.humidity_a,
        "humidity_b": reading.humidity_b,
        "pressure": reading.pressure,
        # AQI
        "aqi_value": reading.aqi_value,
        "aqi_category": reading.aqi_category,
        "aqi_color": reading.aqi_color,
        # Health / channel diagnostics
        "channel_disagreement": reading.channel_disagreement,
        "channel_a_status": reading.channel_a_status,
        "channel_b_status": reading.channel_b_status,
        "confidence": reading.confidence,
        "channel_flags": reading.channel_flags,
        "health_status": health_status,
        "health_reason": health_reason,
        "health_reasons": reasons,
    }
    if full:
        return data
    return {k: v for k, v in data.items() if k in PUBLIC_READING_FIELDS}


def bucket_start_expr(bucket: str, tz: str):
    """
    SQL for the start of the time bucket a reading falls in. "1d" buckets are
    local calendar days in [tz], so they follow daylight saving time; shorter
    buckets are aligned to local midnight.
    """
    if bucket == "1d":
        local_day = func.date_trunc("day", func.timezone(tz, Reading.timestamp))
        return func.timezone(tz, local_day)
    origin = datetime(2001, 1, 1, tzinfo=ZoneInfo(tz))
    return func.date_bin(literal(BUCKETS[bucket]), Reading.timestamp, literal(origin))


# Samples left out of averages: the sensor was judged offline or unreliable.
USABLE_FOR_AVERAGES = (
    (Reading.health_status.is_(None))
    | (Reading.health_status.notin_(("offline", "unreliable")))
)


class ReadingRepository:
    """
    Repository for reading data access.
    
    PAGINATION:
    All list methods support pagination with limit/offset.
    - Default limit: 100 (reasonable for mobile)
    - Max limit: 1000 (prevents memory exhaustion)
    - Offset: 0-based
    """
    def __init__(self, session: AsyncSession):
        self.session = session

    async def create(self, data: ReadingCreate) -> Reading:
        """
        Create a new reading record.
        """
        reading = Reading(**data.model_dump())
        self.session.add(reading)
        await self.session.commit()
        await self.session.refresh(reading)
        return reading
        
    async def create_bulk(self, readings_data: list[ReadingCreate]) -> int:
        """
        Bulk insert readings, skipping any (sensor_id, timestamp) already stored
        (a sensor that hasn't reported since the last poll). Returns how many
        rows were actually inserted.
        """
        if not readings_data:
            return 0
        rows = [data.model_dump() for data in readings_data]
        # The model's attribute names differ from some column names
        # ("pm2.5" etc.), so map through the mapper.
        mapper_cols = {c.key: c for c in Reading.__mapper__.column_attrs}
        values = [
            {mapper_cols[k].columns[0].name: v for k, v in row.items() if k in mapper_cols}
            for row in rows
        ]
        stmt = (
            pg_insert(Reading.__table__)
            .values(values)
            .on_conflict_do_nothing(index_elements=["sensor_id", "timestamp"])
        )
        result = await self.session.execute(stmt)
        await self.session.commit()
        return result.rowcount

    async def get_for_sensor(
        self,
        sensor_id: UUID,
        start_time: datetime,
        end_time: datetime,
        limit: int = DEFAULT_LIMIT,
        offset: int = 0,
    ) -> Sequence[Reading]:
        """
        Get readings for a specific sensor within a time range.
        
        PAGINATION:
        - limit: Max number of results (default 100, max 1000)
        - offset: Number of results to skip (for paging)
        
        ORDERING: By timestamp ascending (oldest first)
        
        PERFORMANCE: Uses composite index (sensor_id, timestamp)
        """
        # Enforce max limit to prevent memory exhaustion
        if limit > MAX_LIMIT:
            limit = MAX_LIMIT
        if limit < 1:
            limit = DEFAULT_LIMIT
        if offset < 0:
            offset = 0
            
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= start_time)
            .where(Reading.timestamp <= end_time)
            .order_by(Reading.timestamp.asc())
            .limit(limit)
            .offset(offset)
        )
        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def count_for_sensor(
        self,
        sensor_id: UUID,
        start_time: datetime,
        end_time: datetime,
    ) -> int:
        """
        Count readings for a sensor within a time range.
        
        Useful for pagination: tells frontend total number of pages.
        """
        stmt = (
            select(func.count(Reading.id))
            .where(Reading.sensor_id == sensor_id)
            .where(Reading.timestamp >= start_time)
            .where(Reading.timestamp <= end_time)
        )
        result = await self.session.execute(stmt)
        return result.scalar_one()

    async def aggregate_for_sensors(
        self,
        sensor_ids: list[UUID],
        start: datetime,
        end: datetime,
        bucket: str,
        tz: str,
    ):
        """
        Averages per sensor and time bucket, oldest first.

        Rows: (sensor_id, bucket_start, pm2_5, pm10_0, pm1_0, temperature_est_c,
        humidity_est, pressure, n). Samples flagged offline or unreliable are
        left out. "raw" returns every stored reading unaveraged. "1d" buckets
        are local calendar days in [tz], so they follow daylight saving time;
        shorter buckets are aligned to local midnight.
        """
        columns = (
            func.avg(Reading.pm2_5), func.avg(Reading.pm10_0), func.avg(Reading.pm1_0),
            func.avg(Reading.temperature_est_c), func.avg(Reading.humidity_est),
            func.avg(Reading.pressure), func.count(),
        )
        usable = USABLE_FOR_AVERAGES
        window = (
            Reading.sensor_id.in_(sensor_ids),
            Reading.timestamp >= start,
            Reading.timestamp < end,
            usable,
        )
        if bucket == "raw":
            stmt = (
                select(
                    Reading.sensor_id, Reading.timestamp,
                    Reading.pm2_5, Reading.pm10_0, Reading.pm1_0,
                    Reading.temperature_est_c, Reading.humidity_est, Reading.pressure,
                    literal(1),
                )
                .where(*window)
                .order_by(Reading.sensor_id, Reading.timestamp)
            )
        else:
            bin_start = bucket_start_expr(bucket, tz)
            stmt = (
                select(Reading.sensor_id, bin_start.label("bucket_start"), *columns)
                .where(*window)
                .group_by(Reading.sensor_id, "bucket_start")
                .order_by(Reading.sensor_id, "bucket_start")
            )
        result = await self.session.execute(stmt)
        return result.all()

    async def get_latest_for_sensor(self, sensor_id: UUID) -> Optional[Reading]:
        """
        Get the most recent reading for a sensor.
        
        Useful for map display: show current AQI for each sensor.
        """
        stmt = (
            select(Reading)
            .where(Reading.sensor_id == sensor_id)
            .order_by(Reading.timestamp.desc())
            .limit(1)
        )
        result = await self.session.execute(stmt)
        return result.scalar_one_or_none()

    async def get_latest_for_all_sensors(self) -> Sequence[Reading]:
        """
        Most recent reading of every sensor, one index probe per sensor
        (LATERAL ... LIMIT 1 on the (sensor_id, timestamp) unique index), which
        stays fast however many rows the table holds.
        """
        from app.models.sensor import Sensor

        latest = (
            select(Reading.id)
            .where(Reading.sensor_id == Sensor.id)
            .order_by(Reading.timestamp.desc())
            .limit(1)
            .correlate(Sensor)
            .lateral()
        )
        stmt = (
            select(Reading)
            .select_from(Sensor)
            .join(latest, text("true"))
            .join(Reading, Reading.id == latest.c.id)
        )
        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def get_latest_for_sensors(self, sensor_ids: list[UUID]) -> Sequence[Reading]:
        """Most recent reading for each sensor in [sensor_ids] (same LATERAL approach)."""
        if not sensor_ids:
            return []
        from app.models.sensor import Sensor

        latest = (
            select(Reading.id)
            .where(Reading.sensor_id == Sensor.id)
            .order_by(Reading.timestamp.desc())
            .limit(1)
            .correlate(Sensor)
            .lateral()
        )
        stmt = (
            select(Reading)
            .select_from(Sensor)
            .join(latest, text("true"))
            .join(Reading, Reading.id == latest.c.id)
            .where(Sensor.id.in_(sensor_ids))
        )
        result = await self.session.execute(stmt)
        return result.scalars().all()
