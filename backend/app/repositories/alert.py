"""
Alert Repository - Database Operations for Sensor Alerts

Handles CRUD operations and queries for sensor alerts and email notification logs.
Supports alert lifecycle management, email throttling, and researcher dashboard queries.

KEY FEATURES:
- Alert creation from health monitor
- Email throttling logic (max 1 per week per sensor)
- Alert resolution and acknowledgment tracking
- Dashboard queries (unresolved alerts, recent alerts, etc.)
- Auto-resolution support for transient issues

USAGE:
    alert_repo = AlertRepository(session)

    # Create alert from health monitor
    alert = await alert_repo.create_alert_from_health_issue(health_issue)

    # Check if email throttling allows notification
    can_send = await alert_repo.can_send_email_notification(sensor_id, researcher_email)

    # Get researcher dashboard data
    alerts = await alert_repo.get_unresolved_alerts()
"""

import logging
from datetime import datetime, timedelta
from typing import Dict, List, Optional
from uuid import UUID

from sqlalchemy import select, delete, func, and_, or_, desc, asc, Integer
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.alert import SensorAlert, EmailNotificationLog
from app.models.sensor import Sensor
from app.services.sensor_health_monitor import SensorHealthIssue, AlertSeverity

logger = logging.getLogger(__name__)


class AlertRepository:
    """Repository for managing sensor alerts and email notifications"""

    def __init__(self, session: AsyncSession):
        self.session = session

    async def create_alert_from_health_issue(
        self, health_issue: SensorHealthIssue, auto_resolve_minutes: Optional[int] = None
    ) -> SensorAlert:
        """
        Create a new alert from a detected health issue.

        Args:
            health_issue: Health issue detected by monitoring service
            auto_resolve_minutes: Minutes after which alert auto-resolves (optional)

        Returns:
            Created SensorAlert instance
        """
        # Check if similar alert already exists and is unresolved
        existing_alert = await self._find_similar_unresolved_alert(health_issue)

        if existing_alert:
            # Update existing alert with new occurrence
            existing_alert.last_occurrence = health_issue.timestamp
            existing_alert.details.update(health_issue.details)
            await self.session.commit()
            logger.debug(f"Updated existing alert {existing_alert.id}")
            return existing_alert

        # Create new alert
        alert = SensorAlert(
            sensor_id=health_issue.sensor_id,
            alert_type=health_issue.issue_type,
            severity=health_issue.severity,
            title=self._generate_alert_title(health_issue),
            message=health_issue.message,
            details=health_issue.details,
            created_at=health_issue.timestamp,
            auto_resolve_after_minutes=auto_resolve_minutes,
            last_occurrence=health_issue.timestamp,
        )

        self.session.add(alert)
        await self.session.commit()
        await self.session.refresh(alert)

        logger.info(f"Created new {alert.severity} alert {alert.id} for sensor {alert.sensor_id}")
        return alert

    async def get_unresolved_alerts(
        self,
        sensor_id: Optional[UUID] = None,
        severity: Optional[str] = None,
        limit: Optional[int] = None
    ) -> List[SensorAlert]:
        """
        Get unresolved alerts, optionally filtered by sensor or severity.

        Args:
            sensor_id: Filter by specific sensor (optional)
            severity: Filter by severity level (optional)
            limit: Maximum number of alerts to return (optional)

        Returns:
            List of unresolved alerts, ordered by creation time (newest first)
        """
        stmt = (
            select(SensorAlert)
            .options(selectinload(SensorAlert.sensor))
            .where(SensorAlert.is_resolved == False)
            .order_by(desc(SensorAlert.created_at))
        )

        if sensor_id:
            stmt = stmt.where(SensorAlert.sensor_id == sensor_id)

        if severity:
            stmt = stmt.where(SensorAlert.severity == severity)

        if limit:
            stmt = stmt.limit(limit)

        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def get_critical_alerts(self, hours: int = 24) -> List[SensorAlert]:
        """
        Get critical alerts from the last N hours.

        Args:
            hours: Number of hours to look back

        Returns:
            List of critical alerts
        """
        cutoff_time = datetime.utcnow() - timedelta(hours=hours)

        stmt = (
            select(SensorAlert)
            .options(selectinload(SensorAlert.sensor))
            .where(SensorAlert.severity == AlertSeverity.CRITICAL)
            .where(SensorAlert.created_at >= cutoff_time)
            .order_by(desc(SensorAlert.created_at))
        )

        result = await self.session.execute(stmt)
        return result.scalars().all()

    async def can_send_email_notification(
        self, sensor_id: UUID, researcher_email: str
    ) -> bool:
        """
        Check if email notification can be sent based on throttling rules.

        User specified: "max 1 email per week per sensor"

        Args:
            sensor_id: UUID of the sensor
            researcher_email: Email address of the researcher

        Returns:
            True if email can be sent, False if throttled
        """
        one_week_ago = datetime.utcnow() - timedelta(weeks=1)

        stmt = (
            select(EmailNotificationLog)
            .where(EmailNotificationLog.researcher_email == researcher_email)
            .where(EmailNotificationLog.sensor_id == sensor_id)
            .where(EmailNotificationLog.sent_at >= one_week_ago)
            .where(EmailNotificationLog.delivery_status.in_(["sent", "delivered"]))
        )

        result = await self.session.execute(stmt)
        recent_emails = result.scalars().all()

        can_send = len(recent_emails) == 0

        if not can_send:
            last_email = max(recent_emails, key=lambda e: e.sent_at)
            logger.info(
                f"Email throttled for {researcher_email} about sensor {sensor_id}. "
                f"Last email sent {last_email.sent_at}"
            )

        return can_send

    async def log_email_notification(
        self,
        researcher_email: str,
        email_type: str,
        subject: str,
        sensor_id: Optional[UUID] = None,
        alert_id: Optional[UUID] = None,
        delivery_status: str = "sent",
        delivery_error: Optional[str] = None,
    ) -> EmailNotificationLog:
        """
        Log an email notification for tracking and throttling.

        Args:
            researcher_email: Email address notification was sent to
            email_type: Type of email (single_alert, daily_summary, etc.)
            subject: Email subject line
            sensor_id: Related sensor (optional)
            alert_id: Related alert (optional)
            delivery_status: Delivery status (sent, delivered, failed, bounced)
            delivery_error: Error message if delivery failed (optional)

        Returns:
            Created EmailNotificationLog instance
        """
        log_entry = EmailNotificationLog(
            researcher_email=researcher_email,
            sensor_id=sensor_id,
            alert_id=alert_id,
            email_type=email_type,
            subject=subject,
            delivery_status=delivery_status,
            delivery_error=delivery_error,
            is_throttled_send=True,  # Assume all calls to this method respect throttling
        )

        self.session.add(log_entry)
        await self.session.commit()
        await self.session.refresh(log_entry)

        logger.debug(f"Logged email notification to {researcher_email}: {email_type}")
        return log_entry

    async def acknowledge_alert(self, alert_id: UUID, acknowledged_by: UUID) -> bool:
        """
        Mark an alert as acknowledged by a researcher.

        Args:
            alert_id: UUID of the alert to acknowledge
            acknowledged_by: UUID of the researcher who acknowledged it

        Returns:
            True if alert was acknowledged, False if not found
        """
        stmt = select(SensorAlert).where(SensorAlert.id == alert_id)
        result = await self.session.execute(stmt)
        alert = result.scalar_one_or_none()

        if not alert:
            return False

        alert.acknowledged_at = datetime.utcnow()
        alert.acknowledged_by = acknowledged_by

        await self.session.commit()
        logger.info(f"Alert {alert_id} acknowledged by user {acknowledged_by}")
        return True

    async def resolve_alert(
        self,
        alert_id: UUID,
        resolved_by: Optional[UUID] = None,
        resolution_notes: Optional[str] = None,
    ) -> bool:
        """
        Mark an alert as resolved.

        Args:
            alert_id: UUID of the alert to resolve
            resolved_by: UUID of the user who resolved it (None for auto-resolve)
            resolution_notes: Notes about resolution (optional)

        Returns:
            True if alert was resolved, False if not found
        """
        stmt = select(SensorAlert).where(SensorAlert.id == alert_id)
        result = await self.session.execute(stmt)
        alert = result.scalar_one_or_none()

        if not alert:
            return False

        alert.is_resolved = True
        alert.resolved_at = datetime.utcnow()
        alert.resolved_by = resolved_by
        alert.resolution_notes = resolution_notes

        await self.session.commit()

        resolution_type = "manually" if resolved_by else "automatically"
        logger.info(f"Alert {alert_id} resolved {resolution_type}")
        return True

    async def auto_resolve_stale_alerts(self) -> int:
        """
        Auto-resolve alerts that haven't had new occurrences recently.

        Returns:
            Number of alerts auto-resolved
        """
        current_time = datetime.utcnow()

        # Find alerts eligible for auto-resolution
        stmt = (
            select(SensorAlert)
            .where(SensorAlert.is_resolved == False)
            .where(SensorAlert.auto_resolve_after_minutes.is_not(None))
            .where(SensorAlert.last_occurrence.is_not(None))
        )

        result = await self.session.execute(stmt)
        alerts = result.scalars().all()

        resolved_count = 0

        for alert in alerts:
            minutes_since_last = (current_time - alert.last_occurrence).total_seconds() / 60

            if minutes_since_last >= alert.auto_resolve_after_minutes:
                await self.resolve_alert(
                    alert.id,
                    resolved_by=None,
                    resolution_notes=f"Auto-resolved: No new occurrences for {minutes_since_last:.0f} minutes"
                )
                resolved_count += 1

        logger.info(f"Auto-resolved {resolved_count} stale alerts")
        return resolved_count

    async def get_alert_statistics(self, days: int = 30) -> Dict:
        """
        Get alert statistics for the dashboard.

        Args:
            days: Number of days to analyze

        Returns:
            Dictionary with alert statistics
        """
        cutoff_date = datetime.utcnow() - timedelta(days=days)

        # Total alerts by severity
        severity_stmt = (
            select(
                SensorAlert.severity,
                func.count(SensorAlert.id).label("count")
            )
            .where(SensorAlert.created_at >= cutoff_date)
            .group_by(SensorAlert.severity)
        )

        # Alert types
        type_stmt = (
            select(
                SensorAlert.alert_type,
                func.count(SensorAlert.id).label("count")
            )
            .where(SensorAlert.created_at >= cutoff_date)
            .group_by(SensorAlert.alert_type)
            .order_by(desc(func.count(SensorAlert.id)))
        )

        # Resolution statistics
        resolution_stmt = (
            select(
                func.count(SensorAlert.id).label("total"),
                func.sum(func.cast(SensorAlert.is_resolved, Integer)).label("resolved"),
                func.avg(
                    func.extract('epoch', SensorAlert.resolved_at - SensorAlert.created_at) / 3600
                ).label("avg_resolution_hours")
            )
            .where(SensorAlert.created_at >= cutoff_date)
        )

        # Execute queries
        severity_result = await self.session.execute(severity_stmt)
        type_result = await self.session.execute(type_stmt)
        resolution_result = await self.session.execute(resolution_stmt)

        severity_data = {row.severity: row.count for row in severity_result}
        type_data = [{"type": row.alert_type, "count": row.count} for row in type_result]
        resolution_data = resolution_result.first()

        return {
            "time_period_days": days,
            "alerts_by_severity": severity_data,
            "alerts_by_type": type_data,
            "resolution_stats": {
                "total_alerts": resolution_data.total or 0,
                "resolved_alerts": resolution_data.resolved or 0,
                "resolution_rate": (resolution_data.resolved or 0) / max(resolution_data.total or 1, 1),
                "avg_resolution_hours": resolution_data.avg_resolution_hours or 0,
            }
        }

    async def _find_similar_unresolved_alert(
        self, health_issue: SensorHealthIssue
    ) -> Optional[SensorAlert]:
        """
        Find existing unresolved alert similar to the health issue.

        Prevents creating duplicate alerts for the same ongoing issue.
        """
        stmt = (
            select(SensorAlert)
            .where(SensorAlert.sensor_id == health_issue.sensor_id)
            .where(SensorAlert.alert_type == health_issue.issue_type)
            .where(SensorAlert.is_resolved == False)
            .order_by(desc(SensorAlert.created_at))
            .limit(1)
        )

        result = await self.session.execute(stmt)
        return result.scalar_one_or_none()

    def _generate_alert_title(self, health_issue: SensorHealthIssue) -> str:
        """
        Generate a concise title for the alert.

        Args:
            health_issue: The health issue to create title for

        Returns:
            Short, descriptive alert title
        """
        title_map = {
            "channel_disagreement": "Channel Disagreement Detected",
            "channel_missing": "Channel Data Missing",
            "sensor_offline": "Sensor Offline",
            "sensor_no_data": "No Data Received",
            "statistical_outlier": "Unusual Reading Detected",
        }

        base_title = title_map.get(health_issue.issue_type, "Sensor Health Issue")

        # Add severity indicator for critical alerts
        if health_issue.severity == AlertSeverity.CRITICAL:
            base_title = f"🔴 {base_title}"
        elif health_issue.severity == AlertSeverity.WARNING:
            base_title = f"⚠️  {base_title}"

        return base_title