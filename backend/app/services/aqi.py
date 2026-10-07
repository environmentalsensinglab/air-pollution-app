"""
Air Quality Index (AQI) Calculation Service

This module provides AQI calculation using multiple standards:
- US EPA (default): Used worldwide, especially with PurpleAir sensors
- EU AQI: European standard (available but not default)

WHAT IS AQI?
AQI converts pollutant concentrations (μg/m³) to a 0-500 scale that's
easier for the public to understand. Higher = worse air quality.

US EPA AQI CATEGORIES:
| AQI Range | Category              | Color   | Health Implications                    |
|-----------|-----------------------|---------|----------------------------------------|
| 0-50      | Good                  | Green   | Satisfactory, little or no risk        |
| 51-100    | Moderate              | Yellow  | Acceptable; sensitive groups may react |
| 101-150   | Unhealthy for Sens.   | Orange  | Sensitive groups should limit exposure |
| 151-200   | Unhealthy             | Red     | Everyone may experience health effects |
| 201-300   | Very Unhealthy        | Purple  | Health alert for everyone              |
| 301-500   | Hazardous             | Maroon  | Emergency conditions                   |

ALGORITHM:
The EPA uses linear interpolation within breakpoint ranges:
    AQI = ((I_high - I_low) / (C_high - C_low)) * (C - C_low) + I_low

Where:
- C = pollutant concentration (PM2.5 in μg/m³)
- C_low, C_high = concentration breakpoints below and above C
- I_low, I_high = AQI values corresponding to C_low and C_high

THREAD SAFETY:
All functions are pure (no side effects, no shared state).
Safe to call from multiple async tasks simultaneously.

USAGE:
    from app.services.aqi import calculate_aqi, get_aqi_category
    
    aqi_value = calculate_aqi(pm2_5=35.5)  # Returns 102
    category = get_aqi_category(102)        # Returns "Unhealthy for Sensitive Groups"
"""

from enum import Enum
import math
from typing import Tuple, Optional
from dataclasses import dataclass


# =============================================================================
# AQI ALGORITHM SELECTION
# =============================================================================

class AQIAlgorithm(str, Enum):
    """
    Supported AQI calculation algorithms.
    
    US_EPA: United States Environmental Protection Agency standard (default)
            Most widely used internationally, especially with PurpleAir sensors.
            
    EU: European Air Quality Index
        Different breakpoints, used in Europe.
        Currently implemented but not default.
    """
    US_EPA = "US_EPA"
    EU = "EU"


# =============================================================================
# AQI CATEGORIES
# =============================================================================

class AQICategory(str, Enum):
    """
    AQI category labels matching EPA standards.
    These map to colors on the map display.
    """
    GOOD = "Good"
    MODERATE = "Moderate"
    UNHEALTHY_SENSITIVE = "Unhealthy for Sensitive Groups"
    UNHEALTHY = "Unhealthy"
    VERY_UNHEALTHY = "Very Unhealthy"
    HAZARDOUS = "Hazardous"
    UNKNOWN = "Unknown"  # For missing data or calculation errors


@dataclass(frozen=True)
class AQIBreakpoint:
    """
    Represents a single breakpoint range for AQI calculation.
    
    Attributes:
        c_low: Lower concentration bound (μg/m³)
        c_high: Upper concentration bound (μg/m³)
        i_low: Lower AQI bound
        i_high: Upper AQI bound
        category: Human-readable category label
    """
    c_low: float
    c_high: float
    i_low: int
    i_high: int
    category: AQICategory


# =============================================================================
# US EPA BREAKPOINTS (PM2.5)
# =============================================================================
# Source: EPA Technical Assistance Document for the Reporting of Daily Air
# Quality (2024 revision, effective May 6 2024). These are the breakpoints
# PurpleAir's "US EPA" conversion uses, so matching them here is required to
# reproduce the values shown on the PurpleAir map.
# NOTE: the "Good" ceiling dropped from 12.0 -> 9.0 in the 2024 revision.

US_EPA_PM25_BREAKPOINTS: Tuple[AQIBreakpoint, ...] = (
    AQIBreakpoint(0.0, 9.0, 0, 50, AQICategory.GOOD),
    AQIBreakpoint(9.1, 35.4, 51, 100, AQICategory.MODERATE),
    AQIBreakpoint(35.5, 55.4, 101, 150, AQICategory.UNHEALTHY_SENSITIVE),
    AQIBreakpoint(55.5, 125.4, 151, 200, AQICategory.UNHEALTHY),
    AQIBreakpoint(125.5, 225.4, 201, 300, AQICategory.VERY_UNHEALTHY),
    AQIBreakpoint(225.5, 325.4, 301, 500, AQICategory.HAZARDOUS),
)

# =============================================================================
# EU AQI BREAKPOINTS (PM2.5, hourly)
# =============================================================================
# Source: European Environment Agency
# Note: EU uses different scale (1-5 index, not 0-500)
# We normalize to 0-500 scale for consistency in the app

EU_PM25_BREAKPOINTS: Tuple[AQIBreakpoint, ...] = (
    # EU "Good" (index 1) → maps to AQI 0-50
    AQIBreakpoint(0.0, 10.0, 0, 50, AQICategory.GOOD),
    # EU "Fair" (index 2) → maps to AQI 51-100
    AQIBreakpoint(10.1, 20.0, 51, 100, AQICategory.MODERATE),
    # EU "Moderate" (index 3) → maps to AQI 101-150
    AQIBreakpoint(20.1, 25.0, 101, 150, AQICategory.UNHEALTHY_SENSITIVE),
    # EU "Poor" (index 4) → maps to AQI 151-200
    AQIBreakpoint(25.1, 50.0, 151, 200, AQICategory.UNHEALTHY),
    # EU "Very Poor" (index 5) → maps to AQI 201-300
    AQIBreakpoint(50.1, 75.0, 201, 300, AQICategory.VERY_UNHEALTHY),
    # Beyond EU scale → Hazardous
    AQIBreakpoint(75.1, 500.0, 301, 500, AQICategory.HAZARDOUS),
)


# =============================================================================
# US EPA (BARKJOHN) PURPLEAIR CORRECTION
# =============================================================================
# WHY: PurpleAir's "US EPA" conversion (the default shown on map.purpleair.com)
#      does NOT feed raw PM2.5 into the AQI formula. It first applies the
#      Barkjohn et al. (2021) correction to the cf_1 PM2.5 using relative
#      humidity. Skipping this is why our AQI differed from the website.
#
# INPUT:  pm_cf1  = PurpleAir cf_1 PM2.5 (NOT the "atm" variant), µg/m³
#         humidity = relative humidity, %
# OUTPUT: corrected ("EPA") PM2.5 in µg/m³, to be fed into calculate_aqi_epa.
#
# This is the extended piecewise form used by the EPA AirNow Fire & Smoke map.


def apply_epa_correction(pm_cf1: Optional[float], humidity: Optional[float]) -> Optional[float]:
    """
    Apply the US EPA (Barkjohn 2021) PurpleAir correction to a cf_1 PM2.5 value.

    Returns the corrected PM2.5 (µg/m³), or None if inputs are unusable.
    Requires humidity; without it the EPA correction cannot be reproduced, so
    callers should fall back to the raw value in that case.
    """
    if pm_cf1 is None or humidity is None or pm_cf1 < 0:
        return None

    pa = pm_cf1
    rh = humidity

    if pa < 30:
        corrected = 0.524 * pa - 0.0862 * rh + 5.75
    elif pa < 50:
        # Blend between the <30 and 30-50 slopes
        f = pa / 20.0 - 3.0 / 2.0
        corrected = (0.786 * f + 0.524 * (1 - f)) * pa - 0.0862 * rh + 5.75
    elif pa < 210:
        corrected = 0.786 * pa - 0.0862 * rh + 5.75
    elif pa < 260:
        f = pa / 50.0 - 21.0 / 5.0
        corrected = (
            (0.69 * f + 0.786 * (1 - f)) * pa
            - 0.0862 * rh * (1 - f)
            + 2.966 * f
            + 5.75 * (1 - f)
            + 8.84e-4 * (pa ** 2) * f
        )
    else:
        corrected = 2.966 + 0.69 * pa + 8.84e-4 * (pa ** 2)

    # Correction can dip slightly negative at very clean/low-RH conditions
    return max(corrected, 0.0)


# =============================================================================
# AQI CALCULATION FUNCTIONS
# =============================================================================

def _linear_interpolation(
    c: float,
    c_low: float,
    c_high: float,
    i_low: int,
    i_high: int
) -> int:
    """
    Calculate AQI using linear interpolation formula.
    
    Formula: AQI = ((I_high - I_low) / (C_high - C_low)) * (C - C_low) + I_low
    
    Args:
        c: Pollutant concentration
        c_low: Lower concentration breakpoint
        c_high: Upper concentration breakpoint
        i_low: Lower AQI breakpoint
        i_high: Upper AQI breakpoint
    
    Returns:
        Calculated AQI value (rounded to nearest integer)
    """
    if c_high == c_low:
        return i_low
    
    aqi = ((i_high - i_low) / (c_high - c_low)) * (c - c_low) + i_low
    return math.floor(aqi + 0.5)


def _find_breakpoint(
    concentration: float,
    breakpoints: Tuple[AQIBreakpoint, ...]
) -> Optional[AQIBreakpoint]:
    """
    Find the breakpoint range that contains the given concentration.
    
    Args:
        concentration: PM2.5 concentration in μg/m³
        breakpoints: Tuple of AQIBreakpoint objects
    
    Returns:
        Matching AQIBreakpoint or None if out of range
    """
    for bp in breakpoints:
        if bp.c_low <= concentration <= bp.c_high:
            return bp
    return None


def calculate_aqi_epa(pm2_5: float) -> Tuple[int, AQICategory]:
    """
    Calculate AQI using US EPA formula for PM2.5.
    
    This is the PRIMARY algorithm used by the application.
    
    Args:
        pm2_5: PM2.5 concentration in μg/m³
    
    Returns:
        Tuple of (AQI value, AQI category)
        
    Examples:
        >>> calculate_aqi_epa(5.0)
        (21, AQICategory.GOOD)
        
        >>> calculate_aqi_epa(35.5)
        (101, AQICategory.UNHEALTHY_SENSITIVE)
        
        >>> calculate_aqi_epa(150.5)
        (201, AQICategory.VERY_UNHEALTHY)
    """
    # Handle edge cases
    if pm2_5 is None or pm2_5 < 0:
        return (0, AQICategory.UNKNOWN)
    
    # PM2.5 is reported to 1 decimal place (half-up, like PurpleAir's code;
    # Python's round() is banker's rounding and float-fuzzy at x.x5).
    pm2_5 = math.floor(pm2_5 * 10 + 0.5) / 10

    # Above the top breakpoint the index is capped at 500 (still Hazardous).
    if pm2_5 > 325.4:
        return (500, AQICategory.HAZARDOUS)

    bp = _find_breakpoint(pm2_5, US_EPA_PM25_BREAKPOINTS)
    if bp is None:
        return (0, AQICategory.UNKNOWN)
    
    aqi = _linear_interpolation(pm2_5, bp.c_low, bp.c_high, bp.i_low, bp.i_high)
    return (aqi, bp.category)


def calculate_aqi_eu(pm2_5: float) -> Tuple[int, AQICategory]:
    """
    Calculate AQI using EU formula for PM2.5.
    
    Note: EU uses different breakpoints than EPA.
    This function normalizes to the 0-500 scale for consistency.
    
    Args:
        pm2_5: PM2.5 concentration in μg/m³
    
    Returns:
        Tuple of (AQI value, AQI category)
    """
    # Handle edge cases
    if pm2_5 is None or pm2_5 < 0:
        return (0, AQICategory.UNKNOWN)
    
    pm2_5 = round(pm2_5, 1)
    
    if pm2_5 > 500.0:
        return (500, AQICategory.HAZARDOUS)
    
    bp = _find_breakpoint(pm2_5, EU_PM25_BREAKPOINTS)
    if bp is None:
        return (0, AQICategory.UNKNOWN)
    
    aqi = _linear_interpolation(pm2_5, bp.c_low, bp.c_high, bp.i_low, bp.i_high)
    return (aqi, bp.category)


def calculate_aqi(
    pm2_5: float,
    algorithm: AQIAlgorithm = AQIAlgorithm.US_EPA
) -> Tuple[int, AQICategory]:
    """
    Calculate AQI using the specified algorithm.
    
    This is the MAIN ENTRY POINT for AQI calculation.
    The algorithm can be configured in purpleair_config.py.
    
    Args:
        pm2_5: PM2.5 concentration in μg/m³
        algorithm: Which AQI standard to use (default: US EPA)
    
    Returns:
        Tuple of (AQI value, AQI category)
    
    Thread Safety:
        This function is pure and stateless - safe for concurrent calls.
    
    Performance:
        O(n) where n = number of breakpoints (typically 6).
        In practice, this is O(1) since n is constant.
    
    Examples:
        >>> calculate_aqi(12.5)  # Uses US EPA by default
        (53, AQICategory.MODERATE)
        
        >>> calculate_aqi(12.5, algorithm=AQIAlgorithm.EU)
        (62, AQICategory.MODERATE)
    """
    if algorithm == AQIAlgorithm.EU:
        return calculate_aqi_eu(pm2_5)
    else:
        # Default to US EPA
        return calculate_aqi_epa(pm2_5)


def get_aqi_category(aqi_value: int) -> AQICategory:
    """
    Get the category for a pre-calculated AQI value.
    
    Useful when you already have an AQI and just need the category.
    
    Args:
        aqi_value: AQI value (0-500)
    
    Returns:
        AQI category
    """
    if aqi_value is None or aqi_value < 0:
        return AQICategory.UNKNOWN
    elif aqi_value <= 50:
        return AQICategory.GOOD
    elif aqi_value <= 100:
        return AQICategory.MODERATE
    elif aqi_value <= 150:
        return AQICategory.UNHEALTHY_SENSITIVE
    elif aqi_value <= 200:
        return AQICategory.UNHEALTHY
    elif aqi_value <= 300:
        return AQICategory.VERY_UNHEALTHY
    else:
        return AQICategory.HAZARDOUS


def get_aqi_color(aqi_value: int) -> str:
    """
    Get the standard color for an AQI value.
    
    Colors follow EPA standard and are suitable for map display.
    Returns hex color codes for use in Flutter/web frontends.
    
    Args:
        aqi_value: AQI value (0-500)
    
    Returns:
        Hex color code (e.g., "#00E400" for green)
    """
    if aqi_value is None or aqi_value < 0:
        return "#CCCCCC"  # Gray for unknown
    elif aqi_value <= 50:
        return "#00E400"  # Green - Good
    elif aqi_value <= 100:
        return "#FFFF00"  # Yellow - Moderate
    elif aqi_value <= 150:
        return "#FF7E00"  # Orange - Unhealthy for Sensitive
    elif aqi_value <= 200:
        return "#FF0000"  # Red - Unhealthy
    elif aqi_value <= 300:
        return "#8F3F97"  # Purple - Very Unhealthy
    else:
        return "#7E0023"  # Maroon - Hazardous


def get_aqi_description(category: AQICategory) -> str:
    """
    Get a user-friendly description for an AQI category.
    
    Useful for displaying health recommendations to users.
    
    Args:
        category: AQI category
    
    Returns:
        Description string with health guidance
    """
    descriptions = {
        AQICategory.GOOD: (
            "Air quality is satisfactory, and air pollution poses "
            "little or no risk."
        ),
        AQICategory.MODERATE: (
            "Air quality is acceptable. However, there may be a risk for "
            "some people, particularly those who are unusually sensitive "
            "to air pollution."
        ),
        AQICategory.UNHEALTHY_SENSITIVE: (
            "Members of sensitive groups may experience health effects. "
            "The general public is less likely to be affected."
        ),
        AQICategory.UNHEALTHY: (
            "Some members of the general public may experience health effects; "
            "members of sensitive groups may experience more serious health effects."
        ),
        AQICategory.VERY_UNHEALTHY: (
            "Health alert: The risk of health effects is increased for everyone."
        ),
        AQICategory.HAZARDOUS: (
            "Health warning of emergency conditions: everyone is more likely "
            "to be affected."
        ),
        AQICategory.UNKNOWN: (
            "Air quality data is not available."
        ),
    }
    return descriptions.get(category, descriptions[AQICategory.UNKNOWN])
