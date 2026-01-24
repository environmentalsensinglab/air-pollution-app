"""
Standardized Exception Handling

This module defines custom exceptions and error response formats
for consistent error handling across the API.

WHY THIS MATTERS:
- Consistent JSON error format for all endpoints
- Clear error codes for client-side handling
- Proper HTTP status codes
- Easy to extend for new error types

USAGE IN ROUTES:
    from app.core.exceptions import SensorNotFoundError
    
    if not sensor:
        raise SensorNotFoundError(sensor_id=sensor_id)

ERROR RESPONSE FORMAT:
{
    "error": {
        "code": "SENSOR_NOT_FOUND",
        "message": "Sensor with ID xyz not found",
        "details": {"sensor_id": "xyz"}
    }
}
"""

from typing import Any, Dict, Optional
from fastapi import HTTPException, status


class AppException(HTTPException):
    """
    Base exception for all application errors.
    
    Provides consistent error structure:
    - status_code: HTTP status
    - code: Machine-readable error code (e.g., "SENSOR_NOT_FOUND")
    - message: Human-readable description
    - details: Additional context (optional)
    """
    
    status_code: int = status.HTTP_500_INTERNAL_SERVER_ERROR
    code: str = "INTERNAL_ERROR"
    message: str = "An unexpected error occurred"
    
    def __init__(
        self,
        message: Optional[str] = None,
        details: Optional[Dict[str, Any]] = None,
    ):
        self.message = message or self.__class__.message
        self.details = details or {}
        
        super().__init__(
            status_code=self.status_code,
            detail={
                "error": {
                    "code": self.code,
                    "message": self.message,
                    "details": self.details,
                }
            },
        )


# =============================================================================
# 404 Not Found Errors
# =============================================================================

class NotFoundError(AppException):
    """Base class for 404 errors"""
    status_code = status.HTTP_404_NOT_FOUND
    code = "NOT_FOUND"
    message = "Resource not found"


class SensorNotFoundError(NotFoundError):
    """Raised when a sensor ID doesn't exist in the database"""
    code = "SENSOR_NOT_FOUND"
    
    def __init__(self, sensor_id: str):
        super().__init__(
            message=f"Sensor with ID '{sensor_id}' not found",
            details={"sensor_id": sensor_id},
        )


class ReadingNotFoundError(NotFoundError):
    """Raised when no readings found for a query"""
    code = "READING_NOT_FOUND"
    
    def __init__(self, sensor_id: str, start_time: str = None, end_time: str = None):
        details = {"sensor_id": sensor_id}
        if start_time:
            details["start_time"] = start_time
        if end_time:
            details["end_time"] = end_time
            
        super().__init__(
            message=f"No readings found for sensor '{sensor_id}'",
            details=details,
        )


# =============================================================================
# 400 Bad Request Errors
# =============================================================================

class BadRequestError(AppException):
    """Base class for 400 errors"""
    status_code = status.HTTP_400_BAD_REQUEST
    code = "BAD_REQUEST"
    message = "Invalid request"


class InvalidTimeRangeError(BadRequestError):
    """Raised when start_time > end_time"""
    code = "INVALID_TIME_RANGE"
    
    def __init__(self, start_time: str, end_time: str):
        super().__init__(
            message="Start time must be before end time",
            details={"start_time": start_time, "end_time": end_time},
        )


class InvalidSensorIndexError(BadRequestError):
    """Raised when sensor_index is invalid"""
    code = "INVALID_SENSOR_INDEX"
    
    def __init__(self, sensor_index: int):
        super().__init__(
            message=f"Invalid sensor index: {sensor_index}",
            details={"sensor_index": sensor_index},
        )


# =============================================================================
# 409 Conflict Errors
# =============================================================================

class ConflictError(AppException):
    """Base class for 409 errors"""
    status_code = status.HTTP_409_CONFLICT
    code = "CONFLICT"
    message = "Resource already exists"


class SensorAlreadyMonitoredError(ConflictError):
    """Raised when trying to add a sensor that's already monitored"""
    code = "SENSOR_ALREADY_MONITORED"
    
    def __init__(self, sensor_index: int):
        super().__init__(
            message=f"Sensor {sensor_index} is already being monitored",
            details={"sensor_index": sensor_index},
        )


# =============================================================================
# 503 Service Unavailable Errors
# =============================================================================

class ServiceUnavailableError(AppException):
    """Base class for 503 errors"""
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    code = "SERVICE_UNAVAILABLE"
    message = "Service temporarily unavailable"


class DatabaseConnectionError(ServiceUnavailableError):
    """Raised when database connection fails"""
    code = "DATABASE_CONNECTION_ERROR"
    message = "Unable to connect to database"


class PurpleAirAPIError(ServiceUnavailableError):
    """Raised when PurpleAir API is unreachable"""
    code = "PURPLEAIR_API_ERROR"
    
    def __init__(self, status_code: int = None, message: str = None):
        details = {}
        if status_code:
            details["api_status_code"] = status_code
        super().__init__(
            message=message or "PurpleAir API is temporarily unavailable",
            details=details,
        )


# =============================================================================
# 401/403 Auth Errors (for future use)
# =============================================================================

class UnauthorizedError(AppException):
    """Raised when authentication is required but not provided"""
    status_code = status.HTTP_401_UNAUTHORIZED
    code = "UNAUTHORIZED"
    message = "Authentication required"


class ForbiddenError(AppException):
    """Raised when user lacks permission for an action"""
    status_code = status.HTTP_403_FORBIDDEN
    code = "FORBIDDEN"
    message = "You don't have permission to perform this action"
