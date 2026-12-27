"""
Map API endpoints - place search suggestions and spatial queries

Provides place search suggestions (cities first, then areas and streets) via
MapTiler.
"""

import logging
from typing import List, Optional
from urllib.parse import urlsplit

import httpx
from fastapi import APIRouter, HTTPException, Query
from pydantic import BaseModel

from app.core.cache import get_or_set
from app.core.config import settings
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


def _site_headers() -> dict:
    """
    Say which site is asking. A MapTiler key limited to "allowed HTTP origins"
    refuses a request without one, and a server sends none by itself.
    """
    parts = urlsplit(settings.public_app_url)
    origin = f"{parts.scheme}://{parts.netloc}"
    return {"Origin": origin, "Referer": f"{origin}/"}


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
        # A bounding box, not "country": MapTiler returns nothing at all when
        # "country" is sent, and a box also keeps nearby places that have no
        # country code (for example in Area C).
        "bbox": settings.search_bbox,
    }
    if near_lat is not None and near_lon is not None:
        params["proximity"] = f"{near_lon:.2f},{near_lat:.2f}"

    async def lookup() -> list:
        response = await _client().get(
            MAPTILER_GEOCODING_URL.format(query=query), params=params,
            headers=_site_headers(),
        )
        if response.status_code in (401, 403):
            # The key is wrong or restricted: a server problem, not the user's.
            raise PermissionError(f"MapTiler rejected the search key ({response.status_code})")
        response.raise_for_status()
        return geocoding.parse_features(response.json())

    key = geocoding.cache_key(query, lang, near_lat, near_lon)
    try:
        # Empty answers are not cached: a passing provider problem must not
        # hide a place for a whole day.
        return await get_or_set(key, lookup, ttl=SEARCH_CACHE_TTL, cache_if=bool)
    except PermissionError as e:
        logger.error(str(e))
        raise HTTPException(status_code=502, detail="Search is temporarily unavailable")
    except httpx.TimeoutException:
        raise HTTPException(status_code=503, detail="Search is temporarily unavailable")
    except Exception as e:
        # Never log the query text: it can be a person's address.
        logger.error(f"Search failed: {type(e).__name__}")
        raise HTTPException(status_code=502, detail="Search is temporarily unavailable")
