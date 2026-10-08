"""
Map API endpoints - place search suggestions and spatial queries

Provides endpoints for:
- Place search suggestions (cities first, then areas and streets) via MapTiler
- Sensor queries within geographic bounds
"""

import logging
from typing import List, Optional

import httpx
from fastapi import APIRouter, HTTPException, Query
from pydantic import BaseModel

from app.core.cache import get_or_set
from app.core.config import settings
from app.core.database import AsyncSessionLocal
from app.repositories.reading import ReadingRepository, serialize_reading
from app.repositories.sensor import SensorRepository
from app.services import geocoding

logger = logging.getLogger(__name__)
router = APIRouter(tags=["map"])

MAPTILER_GEOCODING_URL = "https://api.maptiler.com/geocoding/{query}.json"

# One long-lived client: reusing the connection to MapTiler makes a lookup take
# ~0.25 s instead of ~0.8 s (a fresh connection pays DNS and TLS every time).
_http: Optional[httpx.AsyncClient] = None


def _client() -> httpx.AsyncClient:
    global _http
    if _http is None:
        _http = httpx.AsyncClient(timeout=8.0)
    return _http


async def close_http_client() -> None:
    """Called on application shutdown."""
    global _http
    if _http is not None:
        await _http.aclose()
        _http = None

SEARCH_CACHE_TTL = 24 * 3600
MIN_QUERY_LENGTH = 2

# ============================================================================
# MODELS
# ============================================================================

class PlaceSuggestion(BaseModel):
    """One search suggestion."""
    id: str
    name: str
    context: str
    type: str  # city | area | street | other
    lat: float
    lon: float
    bbox: Optional[List[float]] = None  # [west, south, east, north]


# ============================================================================
# ENDPOINTS
# ============================================================================

@router.get("/search", response_model=List[PlaceSuggestion], summary="Place search suggestions")
async def search_places(
    q: str = Query(..., description="What the user has typed so far", max_length=100),
    lang: str = Query("en", pattern="^(en|he)$", description="Language of the names"),
    near_lat: Optional[float] = Query(None, ge=-90, le=90, description="Map center latitude (biases results)"),
    near_lon: Optional[float] = Query(None, ge=-180, le=180, description="Map center longitude (biases results)"),
):
    """
    Up to 6 place suggestions for the text typed so far.

    Cities come first, then neighbourhoods and areas, then landmarks, then
    streets and addresses, so "Eilat" offers the city before any street named
    Eilat. Results are cached for a day.
    """
    query = q.strip()
    if len(query) < MIN_QUERY_LENGTH:
        return []
    if not settings.maptiler_server_key:
        raise HTTPException(status_code=503, detail="Search is not configured on this server")

    params = {
        "key": settings.maptiler_server_key,
        "language": lang if lang == "he" else "en",
        "autocomplete": "true",
        "limit": 10,
        "country": settings.search_countries,
    }
    if near_lat is not None and near_lon is not None:
        params["proximity"] = f"{near_lon:.2f},{near_lat:.2f}"

    async def lookup() -> list:
        response = await _client().get(
            MAPTILER_GEOCODING_URL.format(query=query), params=params
        )
        if response.status_code in (401, 403):
            # The key is wrong or restricted: a server problem, not the user's.
            raise PermissionError(f"MapTiler rejected the search key ({response.status_code})")
        response.raise_for_status()
        return geocoding.parse_features(response.json())

    key = geocoding.cache_key(query, lang, near_lat, near_lon)
    try:
        return await get_or_set(key, lookup, ttl=SEARCH_CACHE_TTL)
    except PermissionError as e:
        logger.error(str(e))
        raise HTTPException(status_code=502, detail="Search is temporarily unavailable")
    except httpx.TimeoutException:
        raise HTTPException(status_code=503, detail="Search is temporarily unavailable")
    except Exception as e:
        # Never log the query text: it can be a person's address.
        logger.error(f"Search failed: {type(e).__name__}")
        raise HTTPException(status_code=502, detail="Search is temporarily unavailable")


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
