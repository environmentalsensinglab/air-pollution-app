import pytest

from app.core.config import Settings

SAFE_PROD = dict(
    environment="production",
    debug=False,
    secret_key="x" * 40,
    cors_origins=["https://air.example.com"],
    allowed_hosts=["api.example.com"],
    public_app_url="https://air.example.com",
)


def test_safe_production_config_loads():
    assert Settings(_env_file=None, **SAFE_PROD).environment == "production"


@pytest.mark.parametrize(
    "override, message",
    [
        ({"debug": True}, "DEBUG"),
        ({"secret_key": "short"}, "SECRET_KEY"),
        ({"cors_origins": ["*"]}, "CORS_ORIGINS"),
        ({"allowed_hosts": ["*"]}, "ALLOWED_HOSTS"),
        ({"public_app_url": "http://air.example.com"}, "PUBLIC_APP_URL"),
        ({"email_backend": "smtp", "smtp_username": "", "smtp_password": ""}, "SMTP_USERNAME"),
    ],
)
def test_insecure_production_config_is_refused(override, message):
    with pytest.raises(ValueError, match=message):
        Settings(_env_file=None, **{**SAFE_PROD, **override})


def test_development_defaults_still_allowed():
    assert Settings(_env_file=None, environment="development", debug=True).debug


def test_sessions_last_twelve_hours_by_default(monkeypatch):
    monkeypatch.delenv("ACCESS_TOKEN_EXPIRE_HOURS", raising=False)
    assert Settings(_env_file=None).access_token_expire_hours == 12


def test_unknown_email_backend_is_refused():
    with pytest.raises(ValueError):
        Settings(_env_file=None, email_backend="carrier-pigeon")
