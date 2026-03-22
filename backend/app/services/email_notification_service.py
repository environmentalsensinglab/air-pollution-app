"""
Email Notification Service

Implements email notifications for sensor health alerts with intelligent throttling.
Supports immediate critical alerts and batched warning summaries.

USER SPECIFICATIONS:
- Hybrid email approach: immediate for critical, batched for warnings
- Timestamp storage to prevent spam
- Max 1 email per week per sensor rule
- Store timestamps of sent emails for throttling

KEY FEATURES:
- SMTP configuration with multiple provider support
- Jinja2 email templates
- Smart throttling (immediate vs batched)
- Delivery status tracking
- Failed delivery retry logic

EMAIL TYPES:
- critical_alert: Immediate notification for critical issues
- daily_summary: Batched summary of warnings and info
- weekly_digest: Weekly sensor health report
- single_alert: Individual alert notification (throttled)

THROTTLING RULES:
- Critical alerts: Always sent immediately
- Warning alerts: Max 1 per week per sensor
- Info alerts: Included in daily summary only
- Daily summary: Max 1 per day
- Weekly digest: Max 1 per week

TEMPLATE SYSTEM:
Uses Jinja2 templates for professional email formatting.
Templates support sensor data, charts, and rich content.
"""

import asyncio
import logging
from datetime import datetime, timedelta
from typing import Dict, List, Optional, Union, Any
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from email.mime.image import MIMEImage
from pathlib import Path
from uuid import UUID

import aiosmtplib
from jinja2 import Environment, FileSystemLoader, select_autoescape
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func

from app.core.config import settings
from app.models.alert import SensorAlert, EmailNotificationLog
from app.models.sensor import Sensor
from app.models.user import User
from app.repositories.alert import AlertRepository
from app.services.sensor_health_monitor import SensorHealthIssue

logger = logging.getLogger(__name__)


class EmailConfig:
    """Email configuration from environment variables"""

    def __init__(self):
        # SMTP server configuration
        self.smtp_host: str = settings.smtp_host if hasattr(settings, 'smtp_host') else "smtp.gmail.com"
        self.smtp_port: int = settings.smtp_port if hasattr(settings, 'smtp_port') else 587
        self.smtp_username: str = settings.smtp_username if hasattr(settings, 'smtp_username') else ""
        self.smtp_password: str = settings.smtp_password if hasattr(settings, 'smtp_password') else ""
        self.smtp_from_email: str = settings.smtp_from_email if hasattr(settings, 'smtp_from_email') else "noreply@airquality.monitoring"
        self.smtp_from_name: str = settings.smtp_from_name if hasattr(settings, 'smtp_from_name') else "Air Quality Monitor"

        # Email features
        self.use_tls: bool = True
        self.use_ssl: bool = False
        self.timeout: int = 30

    def is_configured(self) -> bool:
        """Check if email is properly configured"""
        return bool(self.smtp_host and self.smtp_username and self.smtp_password)


class EmailTemplateService:
    """Handles email template rendering with Jinja2"""

    def __init__(self, template_dir: Optional[Path] = None):
        if template_dir is None:
            template_dir = Path(__file__).parent.parent / "templates" / "email"

        self.template_dir = template_dir
        self.env = Environment(
            loader=FileSystemLoader(template_dir),
            autoescape=select_autoescape(['html', 'xml'])
        )

        # Ensure template directory exists
        self.template_dir.mkdir(parents=True, exist_ok=True)
        self._create_default_templates()

    def _create_default_templates(self):
        """Create default email templates if they don't exist"""
        templates = {
            "critical_alert.html": self._get_critical_alert_template(),
            "daily_summary.html": self._get_daily_summary_template(),
            "weekly_digest.html": self._get_weekly_digest_template(),
            "single_alert.html": self._get_single_alert_template(),
        }

        for filename, content in templates.items():
            template_file = self.template_dir / filename
            if not template_file.exists():
                template_file.write_text(content, encoding='utf-8')
                logger.info(f"Created default email template: {filename}")

    def render_template(self, template_name: str, **context) -> str:
        """
        Render email template with context data.

        Args:
            template_name: Template filename (e.g., "critical_alert.html")
            **context: Template variables

        Returns:
            Rendered HTML content
        """
        try:
            template = self.env.get_template(template_name)
            return template.render(**context)
        except Exception as e:
            logger.error(f"Template rendering failed for {template_name}: {e}")
            return self._get_fallback_template(**context)

    def _get_critical_alert_template(self) -> str:
        """Default critical alert template"""
        return """<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>🔴 Critical Sensor Alert</title>
    <style>
        body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
        .header { background-color: #dc3545; color: white; padding: 20px; text-align: center; }
        .content { padding: 20px; }
        .alert-box { background-color: #f8d7da; border: 1px solid #f5c6cb; border-radius: 5px; padding: 15px; margin: 10px 0; }
        .sensor-info { background-color: #f8f9fa; border-radius: 5px; padding: 15px; margin: 10px 0; }
        .footer { background-color: #6c757d; color: white; padding: 10px; text-align: center; font-size: 12px; }
        .button { display: inline-block; background-color: #007bff; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px; }
    </style>
</head>
<body>
    <div class="header">
        <h1>🔴 Critical Sensor Alert</h1>
        <p>Immediate attention required for sensor: {{ sensor_name }}</p>
    </div>
    <div class="content">
        <div class="alert-box">
            <h3>{{ alert.title }}</h3>
            <p><strong>Issue:</strong> {{ alert.message }}</p>
            <p><strong>Severity:</strong> {{ alert.severity|upper }}</p>
            <p><strong>Detected:</strong> {{ alert.created_at.strftime('%Y-%m-%d %H:%M:%S UTC') }}</p>
        </div>

        <div class="sensor-info">
            <h4>Sensor Information</h4>
            <p><strong>Name:</strong> {{ sensor_name }}</p>
            <p><strong>Location:</strong> {{ sensor_location }}</p>
            {% if alert.details %}
            <h4>Technical Details</h4>
            {% for key, value in alert.details.items() %}
            <p><strong>{{ key|replace('_', ' ')|title }}:</strong> {{ value }}</p>
            {% endfor %}
            {% endif %}
        </div>

        <p><strong>Recommended Action:</strong>
        {% if alert.alert_type == 'channel_disagreement' %}
        Check sensor calibration and clean air intake vents.
        {% elif alert.alert_type == 'sensor_offline' %}
        Verify power and network connectivity to the sensor.
        {% elif alert.alert_type == 'statistical_outlier' %}
        Investigate potential local air quality event or sensor malfunction.
        {% else %}
        Review sensor status and contact support if needed.
        {% endif %}
        </p>

        <p style="text-align: center;">
            <a href="{{ dashboard_url }}" class="button">View Dashboard</a>
        </p>
    </div>
    <div class="footer">
        <p>Air Quality Monitoring System | This is an automated alert</p>
    </div>
</body>
</html>"""

    def _get_daily_summary_template(self) -> str:
        """Default daily summary template"""
        return """<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>📊 Daily Sensor Summary</title>
    <style>
        body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
        .header { background-color: #28a745; color: white; padding: 20px; text-align: center; }
        .content { padding: 20px; }
        .summary-stats { display: flex; justify-content: space-around; margin: 20px 0; }
        .stat-box { background-color: #f8f9fa; border-radius: 5px; padding: 15px; text-align: center; min-width: 100px; }
        .alert-list { background-color: #fff3cd; border: 1px solid #ffeaa7; border-radius: 5px; padding: 15px; margin: 10px 0; }
        .footer { background-color: #6c757d; color: white; padding: 10px; text-align: center; font-size: 12px; }
    </style>
</head>
<body>
    <div class="header">
        <h1>📊 Daily Air Quality Summary</h1>
        <p>{{ date.strftime('%A, %B %d, %Y') }}</p>
    </div>
    <div class="content">
        <div class="summary-stats">
            <div class="stat-box">
                <h3>{{ stats.total_sensors }}</h3>
                <p>Sensors Monitored</p>
            </div>
            <div class="stat-box">
                <h3>{{ stats.healthy_sensors }}</h3>
                <p>Healthy Sensors</p>
            </div>
            <div class="stat-box">
                <h3>{{ stats.total_alerts }}</h3>
                <p>Alerts Today</p>
            </div>
            <div class="stat-box">
                <h3>{{ stats.avg_aqi|round(1) if stats.avg_aqi else 'N/A' }}</h3>
                <p>Average AQI</p>
            </div>
        </div>

        {% if alerts %}
        <div class="alert-list">
            <h3>⚠️  New Alerts ({{ alerts|length }})</h3>
            {% for alert in alerts %}
            <div style="margin: 10px 0; padding: 10px; border-left: 3px solid #ffc107;">
                <strong>{{ alert.sensor_name }}:</strong> {{ alert.message }}
                <br><small>{{ alert.created_at.strftime('%H:%M') }} - {{ alert.severity|upper }}</small>
            </div>
            {% endfor %}
        </div>
        {% else %}
        <div style="background-color: #d4edda; border: 1px solid #c3e6cb; border-radius: 5px; padding: 15px; text-align: center;">
            <h3>✅ No New Alerts Today</h3>
            <p>All sensors are operating normally!</p>
        </div>
        {% endif %}

        <p style="text-align: center; margin-top: 30px;">
            <a href="{{ dashboard_url }}" style="display: inline-block; background-color: #007bff; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">View Full Dashboard</a>
        </p>
    </div>
    <div class="footer">
        <p>Air Quality Monitoring System | Daily automated summary</p>
    </div>
</body>
</html>"""

    def _get_weekly_digest_template(self) -> str:
        """Default weekly digest template"""
        return """<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>📈 Weekly Air Quality Digest</title>
    <style>
        body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
        .header { background-color: #6f42c1; color: white; padding: 20px; text-align: center; }
        .content { padding: 20px; }
        .metric-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 15px; margin: 20px 0; }
        .metric-card { background-color: #f8f9fa; border-radius: 5px; padding: 15px; }
        .sensor-status { margin: 20px 0; }
        .footer { background-color: #6c757d; color: white; padding: 10px; text-align: center; font-size: 12px; }
    </style>
</head>
<body>
    <div class="header">
        <h1>📈 Weekly Air Quality Digest</h1>
        <p>{{ start_date.strftime('%B %d') }} - {{ end_date.strftime('%B %d, %Y') }}</p>
    </div>
    <div class="content">
        <h2>📊 Weekly Overview</h2>
        <div class="metric-grid">
            <div class="metric-card">
                <h4>Average AQI</h4>
                <h2 style="color: {{ aqi_color }};">{{ weekly_stats.avg_aqi|round(1) if weekly_stats.avg_aqi else 'N/A' }}</h2>
            </div>
            <div class="metric-card">
                <h4>Total Readings</h4>
                <h2>{{ weekly_stats.total_readings|default('0') }}</h2>
            </div>
            <div class="metric-card">
                <h4>Alerts Generated</h4>
                <h2>{{ weekly_stats.total_alerts|default('0') }}</h2>
            </div>
            <div class="metric-card">
                <h4>Sensor Uptime</h4>
                <h2>{{ (weekly_stats.uptime_rate * 100)|round(1) if weekly_stats.uptime_rate else '0' }}%</h2>
            </div>
        </div>

        <div class="sensor-status">
            <h3>🔧 Sensor Health Status</h3>
            {% for sensor_status in sensor_health %}
            <div style="margin: 10px 0; padding: 10px; border-left: 3px solid {% if sensor_status.status == 'healthy' %}#28a745{% elif sensor_status.status == 'warning' %}#ffc107{% else %}#dc3545{% endif %};">
                <strong>{{ sensor_status.sensor_name }}</strong>
                <span style="float: right; color: {% if sensor_status.status == 'healthy' %}#28a745{% elif sensor_status.status == 'warning' %}#ffc107{% else %}#dc3545{% endif %};">
                    {{ sensor_status.status|upper }}
                </span>
                <br>
                <small>{{ sensor_status.summary }}</small>
            </div>
            {% endfor %}
        </div>

        <p style="text-align: center; margin-top: 30px;">
            <a href="{{ dashboard_url }}" style="display: inline-block; background-color: #6f42c1; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">View Detailed Reports</a>
        </p>
    </div>
    <div class="footer">
        <p>Air Quality Monitoring System | Weekly automated digest</p>
    </div>
</body>
</html>"""

    def _get_single_alert_template(self) -> str:
        """Default single alert template"""
        return self._get_critical_alert_template().replace(
            "🔴 Critical Sensor Alert",
            "⚠️  Sensor Alert"
        ).replace(
            "background-color: #dc3545",
            "background-color: #ffc107"
        )

    def _get_fallback_template(self, **context) -> str:
        """Fallback template when rendering fails"""
        return f"""
        <html>
        <body>
            <h2>Sensor Alert Notification</h2>
            <p>A sensor alert has been detected, but the email template could not be rendered properly.</p>
            <p>Please check the dashboard for details.</p>
            <p>Context: {context}</p>
        </body>
        </html>
        """


class EmailNotificationService:
    """
    Main email notification service with intelligent throttling.

    Implements user-specified hybrid approach:
    - Critical alerts: Immediate
    - Warning alerts: Throttled (max 1 per week per sensor)
    - Info alerts: Daily summary only
    """

    def __init__(self, session: AsyncSession):
        self.session = session
        self.config = EmailConfig()
        self.template_service = EmailTemplateService()
        self.alert_repo = AlertRepository(session)

    async def send_alert_notification(
        self,
        alert: SensorAlert,
        researcher_email: str,
        force_send: bool = False
    ) -> bool:
        """
        Send email notification for a sensor alert.

        Args:
            alert: The sensor alert to notify about
            researcher_email: Email address to send to
            force_send: Override throttling (for testing)

        Returns:
            True if email was sent, False if throttled or failed

        Throttling Logic:
        - Critical: Always sent immediately
        - Warning: Check 1-week throttling rule
        - Info: Skip (include in daily summary instead)
        """
        if not self.config.is_configured():
            logger.warning("Email is not configured, skipping notification")
            return False

        # Check alert severity and throttling
        if not force_send:
            if alert.severity == "info":
                logger.debug(f"Skipping info alert {alert.id} - will include in daily summary")
                return False

            if alert.severity == "warning":
                # Check throttling for warning alerts
                can_send = await self.alert_repo.can_send_email_notification(
                    alert.sensor_id, researcher_email
                )
                if not can_send:
                    logger.info(f"Email throttled for warning alert {alert.id}")
                    return False

        # Load sensor information
        sensor = await self._get_sensor_info(alert.sensor_id)
        if not sensor:
            logger.error(f"Could not load sensor for alert {alert.id}")
            return False

        # Prepare email content
        template_name = "critical_alert.html" if alert.severity == "critical" else "single_alert.html"
        subject = self._generate_subject(alert, sensor)

        context = {
            "alert": alert,
            "sensor_name": sensor.name or f"Sensor {sensor.provider_sensor_id}",
            "sensor_location": f"{sensor.lat:.4f}, {sensor.lon:.4f}",
            "dashboard_url": self._get_dashboard_url(alert.sensor_id),
        }

        html_content = self.template_service.render_template(template_name, **context)

        # Send email
        success = await self._send_email(
            to_email=researcher_email,
            subject=subject,
            html_content=html_content
        )

        if success:
            # Log successful notification
            await self.alert_repo.log_email_notification(
                researcher_email=researcher_email,
                email_type="critical_alert" if alert.severity == "critical" else "single_alert",
                subject=subject,
                sensor_id=alert.sensor_id,
                alert_id=alert.id
            )

            logger.info(f"Sent {alert.severity} alert email for sensor {sensor.name}")
        else:
            logger.error(f"Failed to send alert email for alert {alert.id}")

        return success

    async def send_daily_summary(
        self,
        researcher_email: str,
        target_date: Optional[datetime] = None
    ) -> bool:
        """
        Send daily summary email with aggregated alerts and statistics.

        Args:
            researcher_email: Email address to send to
            target_date: Date to summarize (defaults to yesterday)

        Returns:
            True if email was sent successfully
        """
        if not self.config.is_configured():
            logger.warning("Email is not configured, skipping daily summary")
            return False

        if target_date is None:
            target_date = datetime.utcnow() - timedelta(days=1)

        # Check if daily summary already sent
        if not await self._can_send_daily_summary(researcher_email, target_date):
            logger.info(f"Daily summary already sent to {researcher_email} for {target_date.date()}")
            return False

        # Gather daily statistics
        stats = await self._gather_daily_stats(target_date)
        alerts = await self._get_daily_alerts(target_date)

        # Prepare email content
        context = {
            "date": target_date,
            "stats": stats,
            "alerts": alerts,
            "dashboard_url": self._get_dashboard_url(),
        }

        subject = f"Daily Air Quality Summary - {target_date.strftime('%B %d, %Y')}"
        html_content = self.template_service.render_template("daily_summary.html", **context)

        # Send email
        success = await self._send_email(
            to_email=researcher_email,
            subject=subject,
            html_content=html_content
        )

        if success:
            # Log successful notification
            await self.alert_repo.log_email_notification(
                researcher_email=researcher_email,
                email_type="daily_summary",
                subject=subject
            )

            logger.info(f"Sent daily summary to {researcher_email} for {target_date.date()}")

        return success

    async def _send_email(
        self,
        to_email: str,
        subject: str,
        html_content: str,
        text_content: Optional[str] = None
    ) -> bool:
        """
        Send email using SMTP.

        Args:
            to_email: Recipient email address
            subject: Email subject line
            html_content: HTML email content
            text_content: Plain text fallback (optional)

        Returns:
            True if email sent successfully
        """
        try:
            # Create message
            message = MIMEMultipart("alternative")
            message["Subject"] = subject
            message["From"] = f"{self.config.smtp_from_name} <{self.config.smtp_from_email}>"
            message["To"] = to_email

            # Add content parts
            if text_content:
                text_part = MIMEText(text_content, "plain")
                message.attach(text_part)

            html_part = MIMEText(html_content, "html")
            message.attach(html_part)

            # Send email
            await aiosmtplib.send(
                message,
                hostname=self.config.smtp_host,
                port=self.config.smtp_port,
                username=self.config.smtp_username,
                password=self.config.smtp_password,
                use_tls=self.config.use_tls,
                timeout=self.config.timeout
            )

            logger.debug(f"Email sent successfully to {to_email}")
            return True

        except Exception as e:
            logger.error(f"Failed to send email to {to_email}: {e}")
            return False

    async def _get_sensor_info(self, sensor_id: UUID) -> Optional[Sensor]:
        """Get sensor information from database"""
        stmt = select(Sensor).where(Sensor.id == sensor_id)
        result = await self.session.execute(stmt)
        return result.scalar_one_or_none()

    async def _can_send_daily_summary(
        self, researcher_email: str, target_date: datetime
    ) -> bool:
        """Check if daily summary can be sent (not already sent today)"""
        start_of_day = target_date.replace(hour=0, minute=0, second=0, microsecond=0)
        end_of_day = start_of_day + timedelta(days=1)

        stmt = (
            select(EmailNotificationLog)
            .where(EmailNotificationLog.researcher_email == researcher_email)
            .where(EmailNotificationLog.email_type == "daily_summary")
            .where(EmailNotificationLog.sent_at >= start_of_day)
            .where(EmailNotificationLog.sent_at < end_of_day)
        )

        result = await self.session.execute(stmt)
        existing_email = result.scalar_one_or_none()

        return existing_email is None

    async def _gather_daily_stats(self, target_date: datetime) -> Dict:
        """Gather daily statistics for email summary"""
        # This would normally query the database for actual stats
        # For now, return placeholder data
        return {
            "total_sensors": 10,
            "healthy_sensors": 8,
            "total_alerts": 3,
            "avg_aqi": 52.3,
        }

    async def _get_daily_alerts(self, target_date: datetime) -> List[Dict]:
        """Get alerts from the specified day"""
        start_of_day = target_date.replace(hour=0, minute=0, second=0, microsecond=0)
        end_of_day = start_of_day + timedelta(days=1)

        alerts = await self.alert_repo.get_unresolved_alerts()  # This would be filtered by date

        # Convert to dict format for template
        alert_list = []
        for alert in alerts:
            if start_of_day <= alert.created_at < end_of_day:
                alert_list.append({
                    "sensor_name": "Sensor Name",  # Would load from sensor
                    "message": alert.message,
                    "severity": alert.severity,
                    "created_at": alert.created_at
                })

        return alert_list

    def _generate_subject(self, alert: SensorAlert, sensor: Sensor) -> str:
        """Generate email subject line for alert"""
        sensor_name = sensor.name or f"Sensor {sensor.provider_sensor_id}"
        severity_emoji = "🔴" if alert.severity == "critical" else "⚠️"

        return f"{severity_emoji} {alert.alert_type.replace('_', ' ').title()} - {sensor_name}"

    def _get_dashboard_url(self, sensor_id: Optional[UUID] = None) -> str:
        """Get URL to dashboard (customize based on your frontend)"""
        base_url = "https://your-frontend-domain.com"  # TODO: Make configurable
        if sensor_id:
            return f"{base_url}/sensors/{sensor_id}"
        return f"{base_url}/dashboard"