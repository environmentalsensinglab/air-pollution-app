"""
Map API endpoints - Location search and spatial queries

Provides endpoints for:
- Geographic location search (geocoding cities/streets via Nominatim)
- Sensor queries within geographic bounds
- Map viewport data for frontend visualization
"""

from typing import Optional
from fastapi import APIRouter, Query, HTTPException
from pydantic import BaseModel
import httpx
import logging

from app.repositories.sensor import SensorRepository
from app.repositories.reading import ReadingRepository, serialize_reading
from app.core.database import AsyncSessionLocal

logger = logging.getLogger(__name__)
router = APIRouter(tags=["map"])

# ============================================================================
# MODELS
# ============================================================================

class LocationBounds(BaseModel):
    """Geographic bounds for a location"""
    north: float = Query(..., description="Northern latitude", ge=-90, le=90)
    south: float = Query(..., description="Southern latitude", ge=-90, le=90)
    east: float = Query(..., description="Eastern longitude", ge=-180, le=180)
    west: float = Query(..., description="Western longitude", ge=-180, le=180)


class BoundsResponse(BaseModel):
    """Response with geographic bounds for a location"""
    query: str
    display_name: str
    lat: float
    lon: float
    # Bounding box: [min_lon, min_lat, max_lon, max_lat]
    bounds: Optional[list] = None  # [west, south, east, north]

    class Config:
        json_schema_extra = {
            "example": {
                "query": "New York",
                "display_name": "New York, United States",
                "lat": 40.7128,
                "lon": -74.0060,
                "bounds": [-74.2565, 40.4960, -73.7282, 40.9176]
            }
        }


# ============================================================================
# ENDPOINTS
# ============================================================================

@router.get("/bounds", response_model=BoundsResponse, summary="Search location by name")
async def search_location_bounds(
    query: str = Query(..., description="City name, street address, or coordinates", min_length=1),
    near_lat: Optional[float] = Query(None, description="Current map center latitude (biases results)"),
    near_lon: Optional[float] = Query(None, description="Current map center longitude (biases results)"),
):
    """
    Search for a location by name and get its geographic bounds.

    Uses Nominatim geocoding (free, no API key required).

    **Examples:**
    - `query=New York` → NYC bounding box
    - `query=Central Park, New York` → Central Park bounds
    - `query=40.7128,-74.0060` → Manhattan center

    **Returns:**
    - Geographic bounding box that can be used to query sensors in that area
    - Latitude/longitude of the location center point
    """

    try:
        # Call Nominatim API (free geocoding)
        async with httpx.AsyncClient() as client:
            params = {
                "q": query,
                "format": "json",
                "limit": 1,
                # Bias results toward Hebrew/English names so Hebrew street and
                # city searches (e.g. "מודיעין") resolve and display correctly.
                "accept-language": "he,en",
                "countrycodes": "il",
            }
            # Prefer results near where the user is currently looking. A small
            # box (~0.3 deg) around the map center sharply improves street-name
            # disambiguation; otherwise fall back to an Israel-wide viewbox.
            if near_lat is not None and near_lon is not None:
                params["viewbox"] = (
                    f"{near_lon - 0.3},{near_lat + 0.3},"
                    f"{near_lon + 0.3},{near_lat - 0.3}"
                )
            else:
                params["viewbox"] = "34.2,33.4,35.9,29.4"

            response = await client.get(
                "https://nominatim.openstreetmap.org/search",
                params=params,
                timeout=10.0,
                headers={"User-Agent": "AirQualityMonitor/1.0"}
            )
            response.raise_for_status()

            results = response.json()

            if not results:
                raise HTTPException(
                    status_code=404,
                    detail=f"Location not found: {query}"
                )

            location = results[0]

            return BoundsResponse(
                query=query,
                display_name=location.get("display_name", query),
                lat=float(location["lat"]),
                lon=float(location["lon"]),
                bounds=location.get("boundingbox"),  # [min_lat, max_lat, min_lon, max_lon]
            )

    except httpx.TimeoutException:
        logger.error(f"Nominatim API timeout while searching for: {query}")
        raise HTTPException(
            status_code=503,
            detail="Location service temporarily unavailable"
        )
    except Exception as e:
        logger.error(f"Error searching for location '{query}': {str(e)}")
        raise HTTPException(
            status_code=500,
            detail="Error searching for location"
        )


@router.get("/sensors-in-bounds", summary="Get sensors within geographic bounds")
async def get_sensors_in_bounds(
    north: float = Query(..., description="Northern latitude", ge=-90, le=90),
    south: float = Query(..., description="Southern latitude", ge=-90, le=90),
    east: float = Query(..., description="Eastern longitude", ge=-180, le=180),
    west: float = Query(..., description="Western longitude", ge=-180, le=180),
):
    """
    Get all sensors with their latest readings within a geographic bounding box.

    **Parameters:**
    - `north`, `south`, `east`, `west`: Geographic bounds (lat/lon coordinates)

    **Returns:**
    - Array of sensors within the bounds with their latest AQI readings
    - Includes color coding for map visualization

    **Example:**
    ```
    GET /map/sensors-in-bounds?north=40.9&south=40.1&east=-73.0&west=-74.0
    ```
    Returns all sensors in the NYC area with latest readings.
    """

    try:
        # Validate bounds
        if south > north:
            raise HTTPException(status_code=400, detail="south must be <= north")
        if west > east:
            raise HTTPException(status_code=400, detail="west must be <= east")

        async with AsyncSessionLocal() as session:
            sensor_repo = SensorRepository(session)
            reading_repo = ReadingRepository(session)

            # Get all sensors within bounds
            sensors = await sensor_repo.get_all_in_bounds(
                north=north, south=south, east=east, west=west
            )

            if not sensors:
                return {"count": 0, "sensors": [], "query": "in_bounds"}

            # Get latest readings for these sensors
            sensor_ids = [s.id for s in sensors]
            latest_readings = await reading_repo.get_latest_for_sensors(sensor_ids)

            # Build response
            readings_by_sensor = {r.sensor_id: r for r in latest_readings}

            response_data = {
                "count": len(sensors),
                "bounds": {"north": north, "south": south, "east": east, "west": west},
                "sensors": [
                    {
                        "id": str(s.id),
                        "provider_sensor_id": s.provider_sensor_id,
                        "name": s.name,
                        "lat": float(s.lat),
                        "lon": float(s.lon),
                        "is_active": s.is_active,
                        "latest_reading": (
                            serialize_reading(readings_by_sensor[s.id])
                            if s.id in readings_by_sensor
                            else None
                        ),
                    }
                    for s in sensors
                ]
            }

            return response_data

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error querying sensors in bounds: {str(e)}")
        raise HTTPException(
            status_code=500,
            detail="Error querying sensors"
        )
