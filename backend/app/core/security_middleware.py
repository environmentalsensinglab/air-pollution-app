"""
Security Hardening Middleware

Implements comprehensive security middleware for the air quality monitoring API.
Provides rate limiting, security headers, input validation, and attack prevention.

Rate limits live in app/core/rate_limit.py (Redis, shared by all processes).

SECURITY FEATURES:
- Security headers (XSS, CSRF, clickjacking protection)
- Input validation and sanitization
- Request size limits
- Suspicious activity detection
- Comprehensive security logging

SECURITY HEADERS:
- Prevents XSS attacks with Content Security Policy
- Prevents clickjacking with X-Frame-Options
- Enforces HTTPS with HSTS
- Prevents MIME sniffing attacks
- Adds security-focused CORS policies
"""

import json
import logging
from typing import Dict

from fastapi import Request, Response, HTTPException, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.time import now_utc

logger = logging.getLogger(__name__)


class SecurityConfig:
    """Configuration for security middleware"""

    # Request limits
    MAX_REQUEST_SIZE = 10 * 1024 * 1024  # 10 MB
    MAX_JSON_FIELDS = 100
    MAX_STRING_LENGTH = 10000

    # Security headers
    SECURITY_HEADERS = {
        "X-Content-Type-Options": "nosniff",
        "X-Frame-Options": "DENY",
        "X-XSS-Protection": "1; mode=block",
        "Referrer-Policy": "strict-origin-when-cross-origin",
        "Permissions-Policy": "geolocation=(), microphone=(), camera=()",
    }

    # Content Security Policy
    CSP_POLICY = (
        "default-src 'self'; "
        "script-src 'self' 'unsafe-inline'; "
        "style-src 'self' 'unsafe-inline'; "
        "img-src 'self' data: https:; "
        "font-src 'self'; "
        "connect-src 'self'; "
        "frame-ancestors 'none'"
    )

    # Suspicious patterns
    SUSPICIOUS_PATTERNS = [
        # SQL injection attempts
        r"(\b(SELECT|INSERT|UPDATE|DELETE|DROP|UNION|CREATE|ALTER)\s)",
        # XSS attempts
        r"(<script|javascript:|onload=|onerror=)",
        # Path traversal
        r"(\.\./|\.\.\\)",
        # Command injection
        r"(\b(system|exec|eval|cmd)\s*\()",
    ]


class SecurityMiddleware(BaseHTTPMiddleware):
    """
    Comprehensive security middleware for the FastAPI application.

    Applied to all requests to provide:
    - Security headers
    - Request size validation
    - Suspicious pattern detection
    - Security event logging
    """

    def __init__(self, app, config: SecurityConfig = None):
        super().__init__(app)
        self.config = config or SecurityConfig()

    async def dispatch(self, request: Request, call_next):
        """Process request through security filters"""
        # Only the security checks are guarded here. HTTPException raised inside
        # middleware is NOT converted by FastAPI's handlers (it would surface as
        # a 500), so rejections are returned as responses directly. Errors from
        # the endpoint itself propagate untouched instead of being disguised as
        # "Security validation error".
        try:
            await self._validate_request_size(request)
            await self._detect_suspicious_patterns(request)
        except HTTPException as e:
            return JSONResponse(status_code=e.status_code, content={"detail": e.detail})

        response = await call_next(request)
        self._add_security_headers(response, request)
        return response

    async def _validate_request_size(self, request: Request):
        """Validate request doesn't exceed size limits"""
        content_length = request.headers.get("content-length")

        if content_length:
            try:
                size = int(content_length)
                if size > self.config.MAX_REQUEST_SIZE:
                    await self._log_security_event(
                        request,
                        "request_too_large",
                        {"content_length": size, "limit": self.config.MAX_REQUEST_SIZE}
                    )
                    raise HTTPException(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        detail="Request too large"
                    )
            except ValueError:
                logger.warning(f"Invalid content-length header: {content_length}")

    async def _detect_suspicious_patterns(self, request: Request):
        """Detect potentially malicious request patterns"""
        import re

        # Check URL path
        path = str(request.url.path)
        query = str(request.url.query)

        # Compile patterns if not cached
        if not hasattr(self, '_compiled_patterns'):
            self._compiled_patterns = [
                re.compile(pattern, re.IGNORECASE)
                for pattern in self.config.SUSPICIOUS_PATTERNS
            ]

        # Check for suspicious patterns in path and query
        for pattern in self._compiled_patterns:
            if pattern.search(path) or pattern.search(query):
                await self._log_security_event(
                    request,
                    "suspicious_pattern",
                    {"pattern": pattern.pattern, "path": path, "query": query}
                )

                # Block obviously malicious requests
                if any(danger in path.lower() for danger in ['../etc/passwd', 'drop table', '<script']):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Invalid request"
                    )

        # Check request body for JSON endpoints
        if request.headers.get("content-type", "").startswith("application/json"):
            await self._validate_json_payload(request)

    async def _validate_json_payload(self, request: Request):
        """Validate JSON payload structure and content"""
        try:
            # This is a simplified check - in a real implementation,
            # you'd want to parse the JSON and validate structure
            body = await request.body()

            if body:
                # Basic size check
                if len(body) > self.config.MAX_REQUEST_SIZE:
                    raise HTTPException(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        detail="JSON payload too large"
                    )

                # Try to parse JSON
                try:
                    data = json.loads(body)
                    await self._validate_json_structure(data, request)
                except json.JSONDecodeError:
                    await self._log_security_event(
                        request,
                        "invalid_json",
                        {"body_size": len(body)}
                    )

        except Exception as e:
            logger.warning(f"JSON validation error: {e}")

    async def _validate_json_structure(self, data: any, request: Request):
        """Validate JSON structure for security issues"""
        if isinstance(data, dict):
            # Check for too many fields
            if len(data) > self.config.MAX_JSON_FIELDS:
                await self._log_security_event(
                    request,
                    "json_too_many_fields",
                    {"field_count": len(data), "limit": self.config.MAX_JSON_FIELDS}
                )

            # Check string field lengths
            for key, value in data.items():
                if isinstance(value, str) and len(value) > self.config.MAX_STRING_LENGTH:
                    await self._log_security_event(
                        request,
                        "json_string_too_long",
                        {"field": key, "length": len(value), "limit": self.config.MAX_STRING_LENGTH}
                    )

    def _add_security_headers(self, response: Response, request: Request):
        """Add security headers to response"""
        # Add standard security headers
        for header, value in self.config.SECURITY_HEADERS.items():
            response.headers[header] = value

        # Add Content Security Policy
        response.headers["Content-Security-Policy"] = self.config.CSP_POLICY

        # Add HSTS for HTTPS (in production)
        if request.url.scheme == "https":
            response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"

        # Add custom security header
        response.headers["X-Security-Middleware"] = "enabled"

    async def _log_security_event(
        self,
        request: Request,
        event_type: str,
        details: Dict = None
    ):
        """Log security events for monitoring and analysis"""
        event = {
            "timestamp": now_utc().isoformat(),
            "event_type": event_type,
            # Logged only for blocked or suspicious requests (privacy policy).
            "client_ip": request.client.host if request.client else None,
            "user_agent": request.headers.get("user-agent"),
            "method": request.method,
            "path": str(request.url.path),
            "details": details or {}
        }

        # Log as structured JSON for security monitoring
        logger.warning(f"SECURITY_EVENT: {json.dumps(event)}")
