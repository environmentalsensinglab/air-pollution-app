"""JSON responses a browser can revalidate instead of downloading again.

The body is encoded once (no per-request model validation), tagged with a weak
ETag, and sent with "Cache-Control: no-cache": the browser keeps the copy but
asks every time. When nothing changed it gets "304 Not Modified" with no body.
Weak, because the compression middleware may change the bytes in transit.
"""

import hashlib
import json
from typing import Any

from fastapi import Request, Response


def encode(payload: Any) -> str:
    """Compact JSON for the wire."""
    return json.dumps(payload, separators=(",", ":"), ensure_ascii=False, default=str)


def etag_of(body: str) -> str:
    return 'W/"' + hashlib.blake2b(body.encode(), digest_size=12).hexdigest() + '"'


def json_response(request: Request, body: str) -> Response:
    """The body as JSON, or 304 when the client's copy has the same ETag."""
    tag = etag_of(body)
    headers = {"ETag": tag, "Cache-Control": "no-cache"}
    sent = request.headers.get("if-none-match", "")
    if tag in (t.strip() for t in sent.split(",")):
        return Response(status_code=304, headers=headers)
    return Response(content=body, media_type="application/json", headers=headers)
