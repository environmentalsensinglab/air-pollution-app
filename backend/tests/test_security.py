"""Password rules, tokens, rate limits and emails (no database or Redis needed)."""

import uuid
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from jose import jwt

from app.core import mailer, rate_limit
from app.core.config import settings
from app.core.security import (
    ALGORITHM, MAX_PASSWORD_BYTES, create_access_token, decode_token, hash_password,
    password_problem, verify_password,
)
from app.models.user import NO_PASSWORD


@pytest.fixture
def min_length(monkeypatch):
    monkeypatch.setattr(settings, "password_min_length", 10)
    return 10


def test_password_rules(min_length):
    assert password_problem("x" * (min_length - 1)) == "too_short"
    assert password_problem("x" * min_length) is None
    assert password_problem("é" * (MAX_PASSWORD_BYTES // 2 + 1)) == "too_long"
    assert password_problem(" Ada@Example.org ", "ada@example.org") == "same_as_email"
    assert password_problem("סיסמה ארוכה מספיק") is None  # Hebrew is fine


def test_hash_round_trip_and_unusable_hashes():
    hashed = hash_password("a long secret")
    assert hashed.startswith("$2") and "a long secret" not in hashed
    assert verify_password("a long secret", hashed)
    assert not verify_password("another secret", hashed)
    assert not verify_password("anything", NO_PASSWORD)
    assert not verify_password("anything", "not-a-bcrypt-hash")


def _session():
    now = datetime.now(timezone.utc)
    return SimpleNamespace(id=uuid.uuid4(), jwt_token_id="abc", created_at=now,
                           expires_at=now + timedelta(hours=12))


def test_token_round_trip_holds_no_role_or_email():
    user_id = uuid.uuid4()
    claims = decode_token(create_access_token(user_id, _session()))
    assert claims["sub"] == str(user_id)
    assert set(claims) == {"sub", "sid", "jti", "iat", "exp"}


def test_tampered_expired_or_incomplete_tokens_are_refused():
    token = create_access_token(uuid.uuid4(), _session())
    assert decode_token(token[:-2] + ("aa" if token[-2:] != "aa" else "bb")) is None
    assert decode_token(jwt.encode({"sub": "x"}, "another key", algorithm=ALGORITHM)) is None

    old = _session()
    old.expires_at = datetime.now(timezone.utc) - timedelta(seconds=5)
    assert decode_token(create_access_token(uuid.uuid4(), old)) is None

    missing_sid = jwt.encode({"sub": str(uuid.uuid4()), "jti": "a", "exp": 9999999999},
                             settings.secret_key, algorithm=ALGORITHM)
    assert decode_token(missing_sid) is None
    bad_uuid = jwt.encode({"sub": "me", "sid": "you", "jti": "a", "exp": 9999999999},
                          settings.secret_key, algorithm=ALGORITHM)
    assert decode_token(bad_uuid) is None


async def test_rate_limit_allows_requests_when_redis_is_down(monkeypatch):
    class Down:
        def pipeline(self):
            raise ConnectionError("redis is down")

    monkeypatch.setattr(rate_limit, "_redis", lambda: Down())
    assert await rate_limit.hit(rate_limit.LOGIN_PER_IP, "1.2.3.4") is None
    await rate_limit.enforce(rate_limit.LOGIN_PER_IP, "1.2.3.4")  # no exception


async def test_rate_limit_answers_429_with_retry_after(monkeypatch):
    async def over(limit, value):
        return 42

    monkeypatch.setattr(rate_limit, "hit", over)
    with pytest.raises(HTTPException) as raised:
        await rate_limit.enforce(rate_limit.LOGIN_PER_IP, "1.2.3.4")
    assert raised.value.status_code == 429
    assert raised.value.headers["Retry-After"] == "42"


def test_rate_limit_keys_do_not_reveal_the_value():
    key = rate_limit._fingerprint("Ada@Example.org")
    assert "ada" not in key.lower()
    assert key == rate_limit._fingerprint("ada@example.org")


def test_emails_are_bilingual_and_carry_the_link():
    link = "https://example.org/invite?token=abc"
    subject, body = mailer.invitation("Grace Hopper", link, 72, "Ada")
    assert link in body and "Grace Hopper" in body
    assert any("֐" <= ch <= "׿" for ch in subject + body)  # Hebrew text
    subject, body = mailer.password_reset("Grace", "https://example.org/reset-password?token=x", 60)
    assert "reset-password?token=x" in body
    assert any("֐" <= ch <= "׿" for ch in body)


async def test_console_mailer_sends_nothing_over_the_network(monkeypatch, caplog):
    monkeypatch.setattr(settings, "email_backend", "console")
    caplog.set_level("INFO")
    await mailer.send("ada@example.org", "Subject", "Body text")
    assert "Body text" in caplog.text


def test_cors_allows_every_method_the_api_uses():
    """The web app is on another origin: a method CORS leaves out fails in the browser only."""
    from fastapi.middleware.cors import CORSMiddleware

    from app.main import app

    cors = next(m for m in app.user_middleware if m.cls is CORSMiddleware)
    allowed = set(cors.kwargs["allow_methods"])
    used = {method.upper() for path in app.openapi()["paths"].values() for method in path}
    assert {"GET", "POST", "PATCH"} <= used
    assert used <= allowed, used - allowed
