"""
Security Hardening Middleware

Implements comprehensive security middleware for the air quality monitoring API.
Provides rate limiting, security headers, input validation, and attack prevention.

SECURITY FEATURES:
- Rate limiting per IP and per authenticated user
- Security headers (XSS, CSRF, clickjacking protection)
- Input validation and sanitization
- Request size limits
- Suspicious activity detection
- Comprehensive security logging

RATE LIMITING STRATEGY:
- Public endpoints: 100 requests per 15 minutes per IP
- Authenticated endpoints: 1000 requests per 15 minutes per user
- Auth endpoints: 5 login attempts per 15 minutes per IP
- Critical operations: 10 requests per hour per user

SECURITY HEADERS:
- Prevents XSS attacks with Content Security Policy
- Prevents clickjacking with X-Frame-Options
- Enforces HTTPS with HSTS
- Prevents MIME sniffing attacks
- Adds security-focused CORS policies
"""

import logging
import time
import json
from datetime import datetime, timedelta
from typing import Dict, Optional, Set, Tuple
from uuid import UUID
from ipaddress import ip_address, IPv4Address, IPv6Address

from fastapi import Request, Response, HTTPException, status
from fastapi.responses import JSONResponse
from slowapi import Limiter, _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded
from slowapi.util import get_remote_address
from starlette.middleware.base import BaseHTTPMiddleware

logger = logging.getLogger(__name__)


class SecurityConfig:
    """Configuration for security middleware"""

    # Rate limiting
    RATE_LIMIT_PUBLIC = "100/15minutes"  # Public endpoints
    RATE_LIMIT_AUTHENTICATED = "1000/15minutes"  # Authenticated endpoints
    RATE_LIMIT_AUTH = "5/15minutes"  # Authentication endpoints
    RATE_LIMIT_CRITICAL = "10/hour"  # Critical operations (key management, etc.)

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


class RateLimitStore:
    """In-memory rate limit store with automatic cleanup"""

    def __init__(self):
        self._store: Dict[str, Dict] = {}
        self._last_cleanup = time.time()

    def hit(self, key: str, window: int, limit: int) -> Tuple[bool, int, int]:
        """
        Record a hit and check if limit exceeded.

        Args:
            key: Rate limit key (IP or user ID)
            window: Time window in seconds
            limit: Maximum hits per window

        Returns:
            Tuple of (is_allowed, current_count, reset_time)
        """
        now = time.time()
        reset_time = int(now) + window

        # Cleanup old entries periodically
        if now - self._last_cleanup > 300:  # Every 5 minutes
            self._cleanup_expired(now)

        # Get or create bucket
        if key not in self._store:
            self._store[key] = {"hits": [], "reset_time": reset_time}

        bucket = self._store[key]

        # Remove expired hits
        bucket["hits"] = [hit_time for hit_time in bucket["hits"] if now - hit_time < window]

        # Add current hit
        bucket["hits"].append(now)
        current_count = len(bucket["hits"])

        # Update reset time
        bucket["reset_time"] = reset_time

        # Check if limit exceeded
        is_allowed = current_count <= limit

        return is_allowed, current_count, reset_time

    def _cleanup_expired(self, now: float):
        """Remove expired rate limit entries"""
        expired_keys = [
            key for key, bucket in self._store.items()
            if bucket["reset_time"] < now
        ]

        for key in expired_keys:
            del self._store[key]

        self._last_cleanup = now
        logger.debug(f"Cleaned up {len(expired_keys)} expired rate limit entries")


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
        start_time = time.time()

        try:
            # Apply security checks
            await self._validate_request_size(request)
            await self._detect_suspicious_patterns(request)

            # Process the request
            response = await call_next(request)

            # Apply security headers
            self._add_security_headers(response, request)

            # Log security events
            await self._log_request(request, response, start_time)

            return response

        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        except Exception as e:
            # Log security errors
            logger.error(f"Security middleware error: {e}")
            await self._log_security_event(request, "middleware_error", {"error": str(e)})
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Security validation error"
            )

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

    async def _log_request(self, request: Request, response: Response, start_time: float):
        """Log request for security monitoring"""
        duration = time.time() - start_time
        client_ip = get_remote_address(request)

        # Log high-level security events
        if response.status_code >= 400:
            await self._log_security_event(
                request,
                "http_error",
                {
                    "status_code": response.status_code,
                    "duration_ms": round(duration * 1000, 2),
                    "method": request.method,
                    "path": str(request.url.path)
                }
            )

    async def _log_security_event(
        self,
        request: Request,
        event_type: str,
        details: Dict = None
    ):
        """Log security events for monitoring and analysis"""
        event = {
            "timestamp": datetime.utcnow().isoformat(),
            "event_type": event_type,
            "client_ip": get_remote_address(request),
            "user_agent": request.headers.get("user-agent"),
            "method": request.method,
            "path": str(request.url.path),
            "details": details or {}
        }

        # Log as structured JSON for security monitoring
        logger.warning(f"SECURITY_EVENT: {json.dumps(event)}")


class AdaptiveRateLimiter:
    """
    Advanced rate limiter with adaptive rules based on user authentication and endpoint type.

    Provides different rate limits for:
    - Public vs authenticated users
    - Different endpoint types
    - Critical operations
    """

    def __init__(self):
        self.store = RateLimitStore()
        self.config = SecurityConfig()

    def get_rate_limit_key(self, request: Request) -> str:
        """Generate rate limit key based on request context"""
        # Check for authenticated user (this would be populated by auth middleware)
        user_id = getattr(request.state, 'user_id', None)

        if user_id:
            return f"user:{user_id}"
        else:
            # Use IP address for unauthenticated requests
            return f"ip:{get_remote_address(request)}"

    def get_rate_limit_config(self, request: Request) -> Tuple[int, int]:
        """
        Get rate limit configuration for request.

        Returns:
            Tuple of (window_seconds, request_limit)
        """
        path = str(request.url.path)
        is_authenticated = hasattr(request.state, 'user_id')

        # Critical operations (key management, admin functions)
        if any(critical in path for critical in ['/api-keys', '/admin/sensors']):
            return 3600, 10  # 10 requests per hour

        # Authentication endpoints
        if '/auth/' in path:
            return 900, 5  # 5 requests per 15 minutes

        # Authenticated user endpoints
        if is_authenticated:
            return 900, 1000  # 1000 requests per 15 minutes

        # Public endpoints
        return 900, 100  # 100 requests per 15 minutes

    async def check_rate_limit(self, request: Request) -> bool:
        """
        Check if request should be rate limited.

        Args:
            request: FastAPI request object

        Returns:
            True if request is allowed, False if rate limited

        Raises:
            RateLimitExceeded: If rate limit is exceeded
        """
        key = self.get_rate_limit_key(request)
        window, limit = self.get_rate_limit_config(request)

        is_allowed, current_count, reset_time = self.store.hit(key, window, limit)

        if not is_allowed:
            # Log rate limit exceeded
            logger.warning(
                f"Rate limit exceeded for {key}: {current_count}/{limit} "
                f"in {window}s window, resets at {reset_time}"
            )

            # Add rate limit headers to the exception
            raise RateLimitExceeded(
                detail=f"Rate limit exceeded: {current_count}/{limit}",
                response=JSONResponse(
                    status_code=429,
                    content={"detail": "Rate limit exceeded", "retry_after": reset_time},
                    headers={
                        "X-RateLimit-Limit": str(limit),
                        "X-RateLimit-Remaining": str(max(0, limit - current_count)),
                        "X-RateLimit-Reset": str(reset_time),
                        "Retry-After": str(reset_time - int(time.time())),
                    }
                )
            )

        return True


# Global rate limiter instance
rate_limiter = Limiter(
    key_func=get_remote_address,
    storage_uri="memory://",
    default_limits=["100/15minutes"]
)

adaptive_rate_limiter = AdaptiveRateLimiter()


# Request validation utilities
def validate_uuid(value: str) -> bool:
    """Validate UUID format"""
    try:
        UUID(value)
        return True
    except ValueError:
        return False


def validate_ip_address(value: str) -> bool:
    """Validate IP address format"""
    try:
        ip_address(value)
        return True
    except ValueError:
        return False


def sanitize_string(value: str, max_length: int = 1000) -> str:
    """Sanitize string input"""
    if not isinstance(value, str):
        return ""

    # Truncate if too long
    if len(value) > max_length:
        value = value[:max_length]

    # Remove potentially dangerous characters
    dangerous_chars = ['<', '>', '"', "'", '&', '\x00']
    for char in dangerous_chars:
        value = value.replace(char, '')

    return value.strip()


class SecurityHeaders:
    """Utility class for security header management"""

    @staticmethod
    def add_cors_headers(response: Response, request: Request):
        """Add secure CORS headers"""
        origin = request.headers.get("origin")

        # Only allow specific origins in production
        allowed_origins = [
            "http://localhost:3000",
            "http://localhost:8080",
            "https://your-production-domain.com"  # Replace with actual domain
        ]

        if origin in allowed_origins:
            response.headers["Access-Control-Allow-Origin"] = origin
            response.headers["Access-Control-Allow-Credentials"] = "true"
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, DELETE, OPTIONS"
            response.headers["Access-Control-Allow-Headers"] = "Authorization, Content-Type"
            response.headers["Access-Control-Max-Age"] = "3600"

    @staticmethod
    def add_api_security_headers(response: Response):
        """Add API-specific security headers"""
        response.headers["X-API-Version"] = "1.0"
        response.headers["X-Served-By"] = "Air-Quality-Monitor"
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"