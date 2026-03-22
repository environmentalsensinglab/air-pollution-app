"""
Alert Management API Endpoints

Provides comprehensive alert management for researchers to monitor sensor health
and receive notifications about system issues.

FEATURES:
- View unresolved alerts and alert history
- Acknowledge and resolve alerts
- Alert statistics and dashboard data
- Email notification management
- Sensor health summaries

AUTHENTICATION:
All endpoints require researcher authentication.
"""

import logging
from datetime import datetime, timedelta
from typing import List, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, delete, and_
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.api.v1.auth import get_current_researcher
from app.models.user import User
from app.models.alert import SensorAlert
from app.repositories.alert import AlertRepository
from app.schemas.alert import (
    AlertRead,
    AlertSummary,
    AlertResolution,
    AlertStatistics,
    SensorHealthSummary,
    AlertFilter,
    AlertBulkAction,
)

logger = logging.getLogger(__name__)

router = APIRouter(tags=["Alert Management"])


@router.get("/alerts", response_model=List[AlertSummary])
async def get_alerts(
    sensor_id: Optional[UUID] = Query(None, description="Filter by specific sensor"),
    severity: Optional[str] = Query(None, description="Filter by severity: info, warning, critical"),
    is_resolved: Optional[bool] = Query(None, description="Filter by resolution status"),
    limit: int = Query(50, ge=1, le=1000, description="Maximum number of alerts to return"),
    offset: int = Query(0, ge=0, description="Number of alerts to skip"),
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Get alerts with optional filtering.

    **Query Parameters:**
    - `sensor_id`: Filter alerts for specific sensor
    - `severity`: Filter by severity level
    - `is_resolved`: Show only resolved (true) or unresolved (false) alerts
    - `limit`: Maximum results (1-1000)
    - `offset`: Skip N results for pagination

    **Default:** Returns 50 most recent unresolved alerts
    """
    alert_repo = AlertRepository(session)

    # Apply filters
    if is_resolved is None and sensor_id is None and severity is None:
        # Default: unresolved alerts
        alerts = await alert_repo.get_unresolved_alerts(limit=limit)
    else:
        # Custom filter - would implement in repository
        all_alerts = await alert_repo.get_unresolved_alerts(
            sensor_id=sensor_id,
            severity=severity,
            limit=limit
        )
        alerts = all_alerts

    # Convert to summary format for list view
    alert_summaries = [AlertSummary.from_alert(alert) for alert in alerts]

    logger.info(f"Retrieved {len(alert_summaries)} alerts for user {current_user.email}")
    return alert_summaries


@router.get("/alerts/{alert_id}", response_model=AlertRead)
async def get_alert_details(
    alert_id: UUID,
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """Get detailed information for a specific alert."""
    alert_repo = AlertRepository(session)

    # Get alert details (would implement in repository)
    stmt = select(SensorAlert).where(SensorAlert.id == alert_id)
    result = await session.execute(stmt)
    alert = result.scalar_one_or_none()

    if not alert:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Alert not found"
        )

    return AlertRead.from_attributes(alert)


@router.post("/alerts/{alert_id}/acknowledge", response_model=dict)
async def acknowledge_alert(
    alert_id: UUID,
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Acknowledge an alert (mark as seen by researcher).

    **Effect:** Alert remains active but is marked as acknowledged
    with timestamp and user information.
    """
    alert_repo = AlertRepository(session)

    success = await alert_repo.acknowledge_alert(alert_id, current_user.id)

    if not success:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Alert not found"
        )

    logger.info(f"Alert {alert_id} acknowledged by {current_user.email}")

    return {
        "status": "success",
        "message": "Alert acknowledged",
        "acknowledged_by": current_user.email,
        "acknowledged_at": datetime.utcnow().isoformat()
    }


@router.post("/alerts/{alert_id}/resolve", response_model=dict)
async def resolve_alert(
    alert_id: UUID,
    resolution: AlertResolution,
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Resolve an alert (mark as fixed).

    **Body Parameters:**
    - `resolution_notes`: Optional notes about how the issue was resolved

    **Effect:** Alert is marked as resolved and will not appear in
    active alerts list.
    """
    alert_repo = AlertRepository(session)

    success = await alert_repo.resolve_alert(
        alert_id,
        resolved_by=current_user.id,
        resolution_notes=resolution.resolution_notes
    )

    if not success:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Alert not found"
        )

    logger.info(f"Alert {alert_id} resolved by {current_user.email}")

    return {
        "status": "success",
        "message": "Alert resolved",
        "resolved_by": current_user.email,
        "resolved_at": datetime.utcnow().isoformat(),
        "resolution_notes": resolution.resolution_notes
    }


@router.get("/alerts/statistics", response_model=AlertStatistics)
async def get_alert_statistics(
    days: int = Query(30, ge=1, le=365, description="Number of days to analyze"),
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Get alert statistics for dashboard.

    **Query Parameters:**
    - `days`: Time period to analyze (1-365 days)

    **Response includes:**
    - Alerts by severity and type
    - Resolution statistics
    - Trend analysis
    """
    alert_repo = AlertRepository(session)

    stats = await alert_repo.get_alert_statistics(days=days)

    logger.info(f"Alert statistics requested by {current_user.email} for {days} days")
    return AlertStatistics(**stats)


@router.get("/sensors/{sensor_id}/health", response_model=SensorHealthSummary)
async def get_sensor_health(
    sensor_id: UUID,
    hours: int = Query(24, ge=1, le=168, description="Hours of data to analyze"),
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Get comprehensive health summary for a specific sensor.

    **Query Parameters:**
    - `hours`: Time period to analyze (1-168 hours = 1 week max)

    **Response includes:**
    - Channel health statistics
    - Recent alert history
    - Performance metrics
    - Health trends
    """
    from app.services.sensor_health_monitor import SensorHealthMonitor

    health_monitor = SensorHealthMonitor(session)
    health_summary = await health_monitor.get_sensor_health_summary(sensor_id, hours)

    return SensorHealthSummary(**health_summary)


@router.post("/alerts/bulk-action", response_model=dict)
async def bulk_alert_action(
    action: AlertBulkAction,
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Perform bulk action on multiple alerts.

    **Supported Actions:**
    - `acknowledge`: Acknowledge multiple alerts at once
    - `resolve`: Resolve multiple alerts at once

    **Body Parameters:**
    - `alert_ids`: List of alert IDs (max 100)
    - `action`: Action to perform
    - `notes`: Optional notes for resolution

    **Example:**
    ```json
    {
        "alert_ids": ["uuid1", "uuid2", "uuid3"],
        "action": "resolve",
        "notes": "Fixed by restarting sensors"
    }
    ```
    """
    alert_repo = AlertRepository(session)

    if len(action.alert_ids) > 100:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Maximum 100 alerts per bulk action"
        )

    success_count = 0
    failed_count = 0

    for alert_id in action.alert_ids:
        try:
            if action.action == "acknowledge":
                success = await alert_repo.acknowledge_alert(alert_id, current_user.id)
            elif action.action == "resolve":
                success = await alert_repo.resolve_alert(
                    alert_id,
                    resolved_by=current_user.id,
                    resolution_notes=action.notes
                )
            else:
                continue

            if success:
                success_count += 1
            else:
                failed_count += 1

        except Exception as e:
            logger.error(f"Bulk action failed for alert {alert_id}: {e}")
            failed_count += 1

    logger.info(
        f"Bulk action '{action.action}' by {current_user.email}: "
        f"{success_count} succeeded, {failed_count} failed"
    )

    return {
        "status": "completed",
        "action": action.action,
        "total_requested": len(action.alert_ids),
        "successful": success_count,
        "failed": failed_count,
        "performed_by": current_user.email,
        "timestamp": datetime.utcnow().isoformat()
    }


@router.delete("/alerts/resolved", response_model=dict)
async def cleanup_resolved_alerts(
    older_than_days: int = Query(30, ge=1, le=365, description="Delete resolved alerts older than N days"),
    current_user: User = Depends(get_current_researcher),
    session: AsyncSession = Depends(get_session)
):
    """
    Clean up old resolved alerts to manage database size.

    **Query Parameters:**
    - `older_than_days`: Delete resolved alerts older than N days

    **Note:** This permanently deletes alert records. Use with caution.
    Unresolved alerts are never deleted.
    """
    cutoff_date = datetime.utcnow() - timedelta(days=older_than_days)

    # Delete resolved alerts older than cutoff
    stmt = delete(SensorAlert).where(
        and_(
            SensorAlert.is_resolved == True,
            SensorAlert.resolved_at < cutoff_date
        )
    )

    result = await session.execute(stmt)
    await session.commit()

    deleted_count = result.rowcount

    logger.warning(
        f"Alert cleanup by {current_user.email}: "
        f"deleted {deleted_count} resolved alerts older than {older_than_days} days"
    )

    return {
        "status": "success",
        "deleted_count": deleted_count,
        "cutoff_date": cutoff_date.isoformat(),
        "performed_by": current_user.email,
        "timestamp": datetime.utcnow().isoformat()
    }