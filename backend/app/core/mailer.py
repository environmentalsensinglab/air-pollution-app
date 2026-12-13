"""
Outgoing email: invitations and password-reset links.

EMAIL_BACKEND=console (development, the default) prints each email in the API
log, links included, so the flows can be tried without an email account.
EMAIL_BACKEND=smtp sends through SMTP_HOST with STARTTLS on port 587 (the lab
Gmail account with an App Password). Never use console in production: links
in a log can be used by anyone who reads the log.

Emails are plain text and bilingual (Hebrew, then English), because we don't
know the reader's language when inviting them.
"""

import logging
from email.message import EmailMessage
from email.utils import formataddr

import aiosmtplib

from app.core.config import settings

logger = logging.getLogger(__name__)


class EmailError(Exception):
    """The email could not be sent."""


async def send(to: str, subject: str, body: str) -> None:
    if settings.email_backend == "console":
        # Development only: print the email so its link can be followed.
        logger.warning(
            "EMAIL (console backend, not sent)\n"
            f"To: {to}\nSubject: {subject}\n\n{body}\n"
            "--- end of email ---"
        )
        return

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["From"] = formataddr((settings.smtp_from_name, sender))
    message["To"] = to
    message["Subject"] = subject
    message.set_content(body)
    try:
        await aiosmtplib.send(
            message,
            hostname=settings.smtp_host,
            port=settings.smtp_port,
            username=settings.smtp_username,
            password=settings.smtp_password,
            start_tls=settings.smtp_port == 587,
            use_tls=settings.smtp_port == 465,
            timeout=20,
        )
    except Exception as e:
        # The address is personal data: log the failure, not the recipient.
        logger.error(f"Email could not be sent ({type(e).__name__})")
        raise EmailError(str(type(e).__name__)) from e


# --------------------------------------------------------------------- texts

def invitation(full_name: str, link: str, hours: int, invited_by: str) -> tuple[str, str]:
    subject = "הזמנה לניטור איכות אוויר / Invitation to Air Quality Monitor"
    body = f"""שלום {full_name},

{invited_by} הזמין/ה אותך לחשבון בשירות ניטור איכות האוויר.
כדי לבחור סיסמה ולהפעיל את החשבון, פתח/י את הקישור (תקף {hours} שעות):
{link}

אם לא ציפית להזמנה הזו, אפשר להתעלם מהודעה זו.

---

Hello {full_name},

{invited_by} invited you to an account on the Air Quality Monitor.
To choose a password and activate the account, open this link (valid for {hours} hours):
{link}

If you weren't expecting this invitation, you can ignore this email.
"""
    return subject, body


def password_reset(full_name: str, link: str, minutes: int) -> tuple[str, str]:
    subject = "איפוס סיסמה / Password reset - Air Quality Monitor"
    body = f"""שלום {full_name},

התקבלה בקשה לאפס את הסיסמה לחשבון שלך. לבחירת סיסמה חדשה פתח/י את הקישור (תקף {minutes} דקות):
{link}

אם לא ביקשת זאת, אפשר להתעלם מהודעה זו. הסיסמה הנוכחית לא תשתנה.

---

Hello {full_name},

Someone asked to reset the password of your account. To choose a new password, open this link (valid for {minutes} minutes):
{link}

If this wasn't you, ignore this email. Your current password stays the same.
"""
    return subject, body


def admin_code(full_name: str, code: str, what_he: str, what_en: str, minutes: int) -> tuple[str, str]:
    subject = "קוד אישור / Confirmation code - Air Quality Monitor"
    body = f"""שלום {full_name},

קוד האישור עבור {what_he} הוא: {code}
הקוד תקף {minutes} דקות. אם לא ביקשת זאת, אל תמסור/י את הקוד לאף אחד ובדוק/י מי משתמש בחשבון.

---

Hello {full_name},

The confirmation code to {what_en} is: {code}
It is valid for {minutes} minutes. If this wasn't you, don't share the code and check who is using your account.
"""
    return subject, body
