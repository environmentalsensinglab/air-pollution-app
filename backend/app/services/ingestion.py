"""
Data ingestion service for PurpleAir sensor readings.

Handles:
- Parsing CSV data from PurpleAir exports
- Converting raw data to Reading schema objects
- Bulk inserting readings into the database
"""

from datetime import datetime
from pathlib import Path
from typing import List
import pandas as pd
from uuid import UUID

from app.schemas.reading import ReadingCreate


def parse_purpleair_csv(
    csv_path: Path,
    sensor_mapping: dict[int, UUID] = None,
) -> List[ReadingCreate]:
    """
    Parse a PurpleAir CSV export and convert to ReadingCreate objects.
    
    **CSV Format Expected:**
    - sensor_index: PurpleAir sensor ID (maps to provider_sensor_id in DB)
    - time_stamp: Unix timestamp (seconds since epoch)
    - humidity: Relative humidity (%)
    - temperature: Temperature (°C)
    - 0.3_um_count, 0.5_um_count, 1.0_um_count, etc.: Particle counts
    
    **Args:**
    - csv_path: Path to CSV file
    - sensor_mapping: Dict mapping sensor_index (int) -> sensor_id (UUID)
                      If None, sensor_id must be provided separately
    
    **Returns:**
    List of ReadingCreate objects ready for bulk insertion
    
    **Raises:**
    - FileNotFoundError: If CSV doesn't exist
    - ValueError: If required columns are missing
    - KeyError: If sensor_index not in mapping
    """
    if not csv_path.exists():
        raise FileNotFoundError(f"CSV file not found: {csv_path}")
    
    # Read CSV
    df = pd.read_csv(csv_path)
    
    # Validate required columns
    required_cols = {"sensor_index", "time_stamp"}
    missing = required_cols - set(df.columns)
    if missing:
        raise ValueError(f"Missing required columns: {missing}")
    
    readings = []
    
    for _, row in df.iterrows():
        sensor_index = int(row["sensor_index"])
        
        # Get sensor_id from mapping
        if sensor_mapping is None:
            raise ValueError("sensor_mapping is required to map sensor_index -> UUID")
        
        if sensor_index not in sensor_mapping:
            # Skip readings for unmapped sensors (may be new sensors)
            continue
        
        sensor_id = sensor_mapping[sensor_index]
        
        # Convert Unix timestamp to datetime
        timestamp = datetime.utcfromtimestamp(int(row["time_stamp"]))
        
        # Extract particle counts (safe access with .get for flexibility)
        reading_data = {
            "sensor_id": sensor_id,
            "timestamp": timestamp,
            "temperature_c": _safe_float(row, "temperature"),
            "humidity": _safe_float(row, "humidity"),
            "pm0_3_um_count": _safe_float(row, "0.3_um_count"),
            "pm0_5_um_count": _safe_float(row, "0.5_um_count"),
            "pm1_0_um_count": _safe_float(row, "1.0_um_count"),
            "pm2_5_um_count": _safe_float(row, "2.5_um_count"),
            "pm5_0_um_count": _safe_float(row, "5.0_um_count"),
            "pm10_0_um_count": _safe_float(row, "10.0_um_count"),
        }
        
        readings.append(ReadingCreate(**reading_data))
    
    return readings


def _safe_float(row: dict, key: str) -> float | None:
    """
    Safely convert a row value to float, returning None if not present or invalid.
    """
    try:
        val = row.get(key)
        if val is None or (isinstance(val, float) and pd.isna(val)):
            return None
        return float(val)
    except (ValueError, TypeError):
        return None
