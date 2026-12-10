"""
The columns researchers can export: what each one is, its unit, the stored
column it comes from, and how to get the same value from PurpleAir's history
API (used by the download script for data we don't hold).

`purpleair` lists the PurpleAir history fields a value is computed from, and
`transform` says how:
- None       the PurpleAir field as is
- "f_to_c"   degrees Fahrenheit to Celsius
- "temp_est" ambient temperature estimate from the housing temperature (°F)
- "hum_est"  ambient humidity estimate from the housing humidity
- "aqi"      US EPA AQI from PM2.5
- "epa"      US EPA (Barkjohn 2021) corrected PM2.5 from cf_1 PM2.5 and humidity
An empty `purpleair` means the value exists only in our database.

`averaged` False: a per-reading value (status, flags) that is only exported
with "raw" (no averaging).
"""

from dataclasses import asdict, dataclass, field
from typing import Dict, List, Optional, Tuple

UG = "µg/m³"
COUNT = "particles/dL"


@dataclass(frozen=True)
class ResearchField:
    name: str
    group: str
    unit: str
    description: str
    column: Optional[str]  # attribute of Reading; None for "aqi" (computed)
    purpleair: Tuple[str, ...] = ()
    transform: Optional[str] = None
    averaged: bool = True
    default: bool = False

    def public(self) -> dict:
        d = asdict(self)
        d.pop("column")
        d["purpleair"] = list(self.purpleair)
        return d


def _pm(size: str, attr: str, pa: str, what: str, default=False) -> List[ResearchField]:
    """A PM mass field: the A/B average, then channel A and channel B."""
    return [
        ResearchField(f"pm{size}", "pm", UG, f"{what}, average of channels A and B (PurpleAir ATM)",
                      f"pm{attr}", (f"pm{pa}_atm",), default=default),
        ResearchField(f"pm{size}_a", "pm_channels", UG, f"{what}, channel A (ATM)",
                      f"pm{attr}_atm_a", (f"pm{pa}_atm_a",)),
        ResearchField(f"pm{size}_b", "pm_channels", UG, f"{what}, channel B (ATM)",
                      f"pm{attr}_atm_b", (f"pm{pa}_atm_b",)),
    ]


def _cf1(size: str, attr: str, pa: str, what: str) -> List[ResearchField]:
    return [
        ResearchField(f"pm{size}_cf_1", "pm_cf1", UG, f"{what}, CF=1, average of channels A and B",
                      f"pm{attr}_cf_1", (f"pm{pa}_cf_1",)),
        ResearchField(f"pm{size}_cf_1_a", "pm_cf1", UG, f"{what}, CF=1, channel A",
                      f"pm{attr}_cf_1_a", (f"pm{pa}_cf_1_a",)),
        ResearchField(f"pm{size}_cf_1_b", "pm_cf1", UG, f"{what}, CF=1, channel B",
                      f"pm{attr}_cf_1_b", (f"pm{pa}_cf_1_b",)),
    ]


def _counts(size: str, attr: str, pa: str) -> List[ResearchField]:
    what = f"Particles of {size.replace('_', '.')} µm and larger"
    return [
        ResearchField(f"count_{size}_um", "counts", COUNT, f"{what}, average of channels A and B",
                      f"pm{attr}_um_count", (f"{pa}_um_count",)),
        ResearchField(f"count_{size}_um_a", "counts", COUNT, f"{what}, channel A",
                      f"pm{attr}_um_count_a", (f"{pa}_um_count_a",)),
        ResearchField(f"count_{size}_um_b", "counts", COUNT, f"{what}, channel B",
                      f"pm{attr}_um_count_b", (f"{pa}_um_count_b",)),
    ]


FIELDS: List[ResearchField] = [
    ResearchField("aqi", "pm", "AQI", "US EPA AQI (2024 breakpoints) of the PM2.5 value in the same row",
                  None, ("pm2.5_atm",), "aqi", default=True),
    *_pm("2_5", "2_5", "2.5", "PM2.5", default=True),
    ResearchField("pm2_5_corrected", "pm", UG,
                  "PM2.5 with the US EPA correction for PurpleAir (Barkjohn et al. 2021), from CF=1 PM2.5 and humidity",
                  "pm2_5_corrected", ("pm2.5_cf_1", "humidity"), "epa"),
    ResearchField("pm2_5_10min", "pm", UG,
                  "PurpleAir's 10-minute running average of PM2.5 at the time of the reading",
                  "pm2_5_10min"),
    *_pm("1_0", "1_0", "1.0", "PM1.0"),
    *_pm("10_0", "10_0", "10.0", "PM10", default=True),
    *_cf1("2_5", "2_5", "2.5", "PM2.5"),
    *_cf1("1_0", "1_0", "1.0", "PM1.0"),
    *_cf1("10_0", "10_0", "10.0", "PM10"),
    ResearchField("temperature_est_c", "climate", "°C",
                  "Estimated outdoor temperature (housing temperature corrected; slope 1.0227, offset -4.80506)",
                  "temperature_est_c", ("temperature",), "temp_est", default=True),
    ResearchField("humidity_est", "climate", "%",
                  "Estimated outdoor relative humidity (housing humidity corrected; slope 1.4498, offset 7.022, clipped to 0-100)",
                  "humidity_est", ("humidity",), "hum_est", default=True),
    ResearchField("temperature_raw_c", "climate", "°C", "Temperature inside the sensor housing",
                  "temperature_c", ("temperature",), "f_to_c"),
    ResearchField("humidity_raw", "climate", "%", "Relative humidity inside the sensor housing",
                  "humidity", ("humidity",)),
    ResearchField("pressure", "climate", "hPa", "Atmospheric pressure", "pressure", ("pressure",), default=True),
    ResearchField("temperature_a_c", "climate_channels", "°C", "Housing temperature, channel A",
                  "temperature_a", ("temperature_a",), "f_to_c"),
    ResearchField("temperature_b_c", "climate_channels", "°C", "Housing temperature, channel B",
                  "temperature_b", ("temperature_b",), "f_to_c"),
    ResearchField("humidity_a", "climate_channels", "%", "Housing humidity, channel A",
                  "humidity_a", ("humidity_a",)),
    ResearchField("humidity_b", "climate_channels", "%", "Housing humidity, channel B",
                  "humidity_b", ("humidity_b",)),
    ResearchField("pressure_a", "climate_channels", "hPa", "Pressure, channel A", "pressure_a", ("pressure_a",)),
    ResearchField("pressure_b", "climate_channels", "hPa", "Pressure, channel B", "pressure_b", ("pressure_b",)),
    *_counts("0_3", "0_3", "0.3"),
    *_counts("0_5", "0_5", "0.5"),
    *_counts("1_0", "1_0", "1.0"),
    *_counts("2_5", "2_5", "2.5"),
    *_counts("5_0", "5_0", "5.0"),
    *_counts("10_0", "10_0", "10.0"),
    ResearchField("channel_disagreement_percent", "diagnostics", "%",
                  "Difference between channel A and B PM2.5, as a percentage of their mean",
                  "channel_disagreement_percent"),
    ResearchField("rssi", "diagnostics", "dBm", "Wi-Fi signal strength", "rssi", ("rssi",)),
    ResearchField("confidence", "diagnostics", "%", "PurpleAir's confidence in the reading (agreement of A and B)",
                  "confidence", averaged=False),
    ResearchField("channel_flags", "diagnostics", "",
                  "PurpleAir channel flags: 0 normal, 1 A downgraded, 2 B downgraded, 3 both",
                  "channel_flags", averaged=False),
    ResearchField("uptime", "diagnostics", "minutes", "Time since the sensor last restarted",
                  "uptime", ("uptime",), averaged=False),
    ResearchField("channel_a_status", "diagnostics", "", "Our check of channel A (healthy, flagged, ...)",
                  "channel_a_status", averaged=False),
    ResearchField("channel_b_status", "diagnostics", "", "Our check of channel B",
                  "channel_b_status", averaged=False),
    ResearchField("health_status", "diagnostics", "",
                  "Our overall verdict for the reading: ok, degraded, unreliable or offline",
                  "health_status", averaged=False),
    ResearchField("health_reason", "diagnostics", "", "Why the reading got that verdict",
                  "health_reason", averaged=False),
]

BY_NAME: Dict[str, ResearchField] = {f.name: f for f in FIELDS}
DEFAULT_FIELDS: List[str] = [f.name for f in FIELDS if f.default]

# Averaging choices: the same as PurpleAir's history API, so both sources line
# up (bucket -> PurpleAir "average" in minutes).
RESEARCH_BUCKETS: Dict[str, int] = {"raw": 0, "10m": 10, "30m": 30, "1h": 60, "6h": 360, "1d": 1440}


def resolve(names: Optional[str], bucket: str) -> List[ResearchField]:
    """
    The fields for a comma-separated list of names (default set if empty).
    Raises ValueError naming unknown fields, or per-reading fields asked for
    with averaging.
    """
    wanted = [n.strip() for n in (names or "").split(",") if n.strip()] or DEFAULT_FIELDS
    unknown = [n for n in wanted if n not in BY_NAME]
    if unknown:
        raise ValueError(f"Unknown fields: {', '.join(unknown)}")
    chosen = list(dict.fromkeys(wanted))  # keep order, drop repeats
    if bucket != "raw":
        per_reading = [n for n in chosen if not BY_NAME[n].averaged]
        if per_reading:
            raise ValueError(
                f"These fields exist only per reading; use bucket=raw: {', '.join(per_reading)}"
            )
    return [BY_NAME[n] for n in chosen]


GROUPS = {
    "pm": "Particulate matter",
    "pm_channels": "Particulate matter per channel",
    "pm_cf1": "Particulate matter, CF=1",
    "climate": "Temperature, humidity and pressure",
    "climate_channels": "Temperature, humidity and pressure per channel",
    "counts": "Particle counts",
    "diagnostics": "Sensor diagnostics",
}
