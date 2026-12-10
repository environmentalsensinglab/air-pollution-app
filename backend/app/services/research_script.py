"""
The download script researchers get from /research/script: the file in
scripts/download_air_quality.py with their selection written into CONFIG.
"""

import pprint
from datetime import datetime, timezone
from pathlib import Path
from typing import List

TEMPLATE = Path(__file__).parent / "scripts" / "download_air_quality.py"
PLACEHOLDER = "CONFIG = {}  # filled in by the server when you download this script"


def _utc(t: datetime) -> str:
    return t.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def render(*, api_url: str, sensors: List[int], start: datetime, end: datetime, bucket: str,
           fields: List[str], extra_fields: List[str], tz: str) -> str:
    config = {
        "api_url": api_url,
        "sensors": sensors,
        "start": _utc(start),
        "end": _utc(end),
        "bucket": bucket,
        "fields": fields,
        "extra_fields": extra_fields,
        "tz": tz,
    }
    text = TEMPLATE.read_text(encoding="utf-8")
    assert text.count(PLACEHOLDER) == 1
    block = "CONFIG = " + pprint.pformat(config, width=100, sort_dicts=False)
    return text.replace(PLACEHOLDER, "# Your selection (edit it to download something else)\n" + block)
