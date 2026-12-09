"""
Place search suggestions (MapTiler Geocoding) with city-first ranking.

MapTiler returns GeoJSON features; this module turns them into the small,
stable shape the app uses and orders them so that typing "Eilat" offers the
city before any street called Eilat. Pure functions: no network here.
"""

import re
from typing import Any, Dict, List, Optional

# How many suggestions the app gets.
MAX_SUGGESTIONS = 6

# MapTiler place types grouped into what a person is looking for.
_CITY_TYPES = {"municipality", "joint_municipality"}
_AREA_TYPES = {
    "place", "locality", "neighbourhood", "neighborhood", "municipal_district",
    "joint_submunicipality", "subregion", "region", "county",
}
_STREET_TYPES = {"road", "address"}

# Lower rank = shown earlier. Cities, then areas, then everything else
# (landmarks, points of interest), then streets and addresses.
_RANK = {"city": 0, "area": 1, "other": 2, "street": 3}


def _kind(place_types: List[str]) -> str:
    types = set(place_types or [])
    if types & _CITY_TYPES:
        return "city"
    if types & _AREA_TYPES:
        return "area"
    if types & _STREET_TYPES:
        return "street"
    return "other"


_POSTAL = re.compile(r"^\d{4,}$")


def _context(place_name: str, text: str) -> str:
    """The part of "Herzl, 5242510 Ramat Gan, Israel" after the name, without
    the country and postal codes: "Ramat Gan"."""
    rest = place_name
    if text and place_name.startswith(text):
        rest = place_name[len(text):].lstrip(", ")
    parts = [p.strip() for p in rest.split(",") if p.strip()]
    cleaned = []
    for part in parts:
        words = [w for w in part.split() if not _POSTAL.match(w)]
        if words:
            cleaned.append(" ".join(words))
    # The country is the same for every result in this app; drop the last part
    # when something more specific precedes it.
    if len(cleaned) > 1:
        cleaned = cleaned[:-1]
    elif cleaned and cleaned[0].lower() in {"israel", "ישראל"}:
        cleaned = []
    return ", ".join(cleaned)


def parse_features(payload: Dict[str, Any]) -> List[Dict[str, Any]]:
    """MapTiler FeatureCollection -> ranked suggestions (at most MAX_SUGGESTIONS)."""
    seen = set()
    items: List[Dict[str, Any]] = []
    for index, feature in enumerate(payload.get("features") or []):
        center = feature.get("center")
        text = feature.get("text") or ""
        if not center or len(center) < 2 or not text:
            continue
        kind = _kind(feature.get("place_type") or [])
        context = _context(feature.get("place_name") or "", text)
        key = (text.lower(), context.lower())
        if key in seen:
            continue
        seen.add(key)
        bbox = feature.get("bbox")
        items.append({
            "id": feature.get("id") or f"{text}-{index}",
            "name": text,
            "context": context,
            "type": kind,
            "lat": float(center[1]),
            "lon": float(center[0]),
            # [west, south, east, north] or null
            "bbox": [float(v) for v in bbox] if bbox and len(bbox) == 4 else None,
            "_order": index,
        })
    # Stable sort: by kind, then by MapTiler's own order (which already
    # reflects text match and proximity).
    items.sort(key=lambda s: (_RANK[s["type"]], s["_order"]))
    for s in items:
        del s["_order"]
    return items[:MAX_SUGGESTIONS]


def cache_key(query: str, lang: str, near_lat: Optional[float], near_lon: Optional[float]) -> str:
    """Nearby map centers share an entry (rounded to 0.1 degree)."""
    near = "none" if near_lat is None or near_lon is None else f"{near_lat:.1f},{near_lon:.1f}"
    # v2: entries cached before the search fix (all empty) are never read again.
    return f"search:v2:{lang}:{query.strip().lower()}:{near}"
