import pytest

from app.core.config import Settings

SAFE_PROD = dict(
    environment="production",
    debug=False,
    secret_key="x" * 40,
    cors_origins=["https://air.example.com"],
    allowed_hosts=["api.example.com"],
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
    ],
)
def test_insecure_production_config_is_refused(override, message):
    with pytest.raises(ValueError, match=message):
        Settings(_env_file=None, **{**SAFE_PROD, **override})


def test_development_defaults_still_allowed():
    assert Settings(_env_file=None, environment="development", debug=True).debug
