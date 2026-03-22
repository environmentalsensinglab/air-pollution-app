"""
Alert Schemas - Pydantic models for API request/response validation

Defines the data structures for sensor alerts in API requests and responses.
Includes schemas for different user roles (researchers vs public users).

KEY SCHEMAS:
- AlertRead: Full alert data for researchers
- AlertSummary: Simplified alert data for dashboard lists
- AlertCreate: Creating new alerts (internal use)
- AlertResolution: Marking alerts as resolved

USER PERMISSIONS:
- Researchers: Can view all alert details, acknowledge, and resolve alerts
- Public users: Limited access to basic alert status only

API INTEGRATION:
Used by alert endpoints for data validation and serialization.
"""

from datetime import datetime
from typing import Dict, List, Optional
from uuid import UUID

from pydantic import BaseModel, Field


class AlertBase(BaseModel):
    """Base schema with common alert fields"""

    alert_type: str = Field(..., example="channel_disagreement")
    severity: str = Field(..., example="warning")
    title: str = Field(..., example="⚠️  Channel Disagreement Detected")
    message: str = Field(..., example="Channels A and B disagree by 32.5%")
    details: Optional[Dict] = Field(None, example={"pm2_5_a": 15.8, "pm2_5_b": 22.1})

    class Config:
        from_attributes = True


class AlertCreate(AlertBase):
    """Schema for creating new alerts (internal use)"""

    sensor_id: UUID
    auto_resolve_after_minutes: Optional[int] = None


class AlertRead(AlertBase):
    """
    Full alert schema for researchers.
    Includes all alert details and lifecycle information.
    """

    id: UUID
    sensor_id: UUID
    created_at: datetime
    acknowledged_at: Optional[datetime] = None
    acknowledged_by: Optional[UUID] = None
    is_resolved: bool
    resolved_at: Optional[datetime] = None
    resolved_by: Optional[UUID] = None
    resolution_notes: Optional[str] = None
    last_occurrence: Optional[datetime] = None

    # Email notification tracking
    notified_at: Optional[datetime] = Field(None, description="When email was sent")

    # Computed properties
    age_hours: Optional[float] = Field(None, description="Age of alert in hours")
    needs_notification: Optional[bool] = Field(None, description="Whether alert needs email notification")

    class Config:
        from_attributes = True


class AlertSummary(BaseModel):
    """
    Simplified alert schema for dashboard lists and public users.
    Contains essential information without sensitive details.
    """

    id: UUID
    sensor_id: UUID
    alert_type: str
    severity: str
    title: str
    created_at: datetime
    is_resolved: bool
    age_hours: Optional[float] = None

    # Basic status indicators
    is_acknowledged: bool = Field(..., description="Whether alert has been acknowledged")
    is_critical: bool = Field(..., description="Whether alert is critical severity")

    class Config:
        from_attributes = True

        @classmethod
        def from_alert(cls, alert) -> "AlertSummary":
            """Create AlertSummary from SensorAlert model"""
            return cls(
                id=alert.id,
                sensor_id=alert.sensor_id,
                alert_type=alert.alert_type,
                severity=alert.severity,
                title=alert.title,
                created_at=alert.created_at,
                is_resolved=alert.is_resolved,
                age_hours=alert.age_hours,
                is_acknowledged=alert.acknowledged_at is not None,
                is_critical=alert.severity == "critical",
            )


class AlertResolution(BaseModel):
    """Schema for resolving alerts"""

    resolution_notes: Optional[str] = Field(None, max_length=1000, example="Issue resolved after sensor reboot")


class AlertAcknowledgment(BaseModel):
    """Schema for acknowledging alerts (no additional data needed)"""
    pass


class AlertStatistics(BaseModel):
    """
    Alert statistics for researcher dashboard.
    Provides insights into alert patterns and system health.
    """

    time_period_days: int
    alerts_by_severity: Dict[str, int] = Field(
        ...,
        example={"critical": 2, "warning": 15, "info": 3}
    )
    alerts_by_type: List[Dict[str, any]] = Field(
        ...,
        example=[
            {"type": "channel_disagreement", "count": 8},
            {"type": "sensor_offline", "count": 5},
            {"type": "statistical_outlier", "count": 3}
        ]
    )
    resolution_stats: Dict[str, any] = Field(
        ...,
        example={
            "total_alerts": 20,
            "resolved_alerts": 15,
            "resolution_rate": 0.75,
            "avg_resolution_hours": 4.2
        }
    )


class SensorHealthSummary(BaseModel):
    """
    Health summary for a specific sensor.
    Used in sensor detail views and health monitoring dashboards.
    """

    sensor_id: UUID
    status: str = Field(..., example="warning")  # healthy, warning, critical, offline
    readings_count: int
    time_period_hours: int

    # Health metrics
    channel_disagreement_rate: float = Field(..., example=0.15, description="Fraction of readings with channel disagreement")
    channel_a_healthy_rate: float = Field(..., example=0.95, description="Fraction of readings with healthy channel A")
    channel_b_healthy_rate: float = Field(..., example=0.87, description="Fraction of readings with healthy channel B")

    # Latest reading info
    latest_reading_time: datetime
    latest_pm25: Optional[float] = None
    latest_channel_status: Dict[str, any] = Field(
        ...,
        example={
            "a": "healthy",
            "b": "warning",
            "disagreement": False
        }
    )


class EmailNotificationSummary(BaseModel):
    """
    Email notification summary for researchers.
    Shows recent email activity and throttling status.
    """

    researcher_email: str
    total_emails: int
    emails_last_24h: int
    emails_last_week: int

    # Throttling status
    can_receive_immediate: bool = Field(..., description="Can receive immediate critical alerts")
    next_allowed_notification: Optional[datetime] = Field(None, description="When next non-critical email can be sent")

    # Recent email types
    recent_email_types: List[str] = Field(
        ...,
        example=["critical_alert", "daily_summary"]
    )

    # Delivery status
    failed_deliveries: int = Field(..., description="Number of failed email deliveries in last week")


class AlertDashboard(BaseModel):
    """
    Complete dashboard data for researchers.
    Aggregates multiple alert-related data sources.
    """

    # Current status
    unresolved_alerts: List[AlertSummary]
    critical_alerts: List[AlertSummary]

    # Statistics
    statistics: AlertStatistics

    # System health
    sensors_with_issues: List[SensorHealthSummary]
    total_sensors_monitored: int
    healthy_sensors_count: int

    # Email status
    email_summary: EmailNotificationSummary

    # Recent activity
    recent_resolutions: List[AlertSummary]

    class Config:
        from_attributes = True


class AlertBulkAction(BaseModel):
    """Schema for bulk alert operations"""

    alert_ids: List[UUID] = Field(..., min_items=1, max_items=100)
    action: str = Field(..., regex="^(acknowledge|resolve)$")
    notes: Optional[str] = Field(None, max_length=1000)


class AlertFilter(BaseModel):
    """Schema for alert filtering and search"""

    sensor_id: Optional[UUID] = None
    alert_type: Optional[str] = None
    severity: Optional[str] = None
    is_resolved: Optional[bool] = None
    created_after: Optional[datetime] = None
    created_before: Optional[datetime] = None
    limit: Optional[int] = Field(50, le=1000, ge=1)
    offset: Optional[int] = Field(0, ge=0)