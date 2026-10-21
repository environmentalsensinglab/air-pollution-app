"""
Access log without query strings.

uvicorn's built-in access log prints the full request URL, including the query
string. For this app that means what a person typed into the place search and
the map position they were looking at would end up in the server logs. This
middleware replaces it: it logs only the method, the path (never the query),
the status and how long the request took.
"""

import logging
import time

logger = logging.getLogger("app.access")


class AccessLogMiddleware:
    """Pure ASGI middleware (cheaper than BaseHTTPMiddleware, no body buffering)."""

    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        started = time.perf_counter()
        status = {"code": 500}

        async def send_wrapper(message):
            if message["type"] == "http.response.start":
                status["code"] = message["status"]
            await send(message)

        try:
            await self.app(scope, receive, send_wrapper)
        finally:
            elapsed_ms = (time.perf_counter() - started) * 1000
            logger.info(
                "%s %s -> %s (%.0f ms)",
                scope.get("method", "?"),
                scope.get("path", "?"),  # path only: no query string, no client address
                status["code"],
                elapsed_ms,
            )
