"""Encryption of stored PurpleAir keys (no database needed)."""

import pytest
from cryptography.fernet import Fernet

from app.core.config import settings
from app.services import purpleair_keys
from app.services.purpleair_keys import PurpleAirKeyError


def test_round_trip_and_rotation(monkeypatch):
    old, new = Fernet.generate_key().decode(), Fernet.generate_key().decode()
    monkeypatch.setattr(settings, "data_encryption_keys", old)
    token = purpleair_keys.encrypt("SECRET-KEY-1234")
    assert "SECRET" not in token
    # Rotation: the new key first, the old one still listed, old tokens still open.
    monkeypatch.setattr(settings, "data_encryption_keys", f"{new},{old}")
    assert purpleair_keys.decrypt(token) == "SECRET-KEY-1234"
    # Without the old key they can't be read, and the error says why.
    monkeypatch.setattr(settings, "data_encryption_keys", new)
    with pytest.raises(PurpleAirKeyError) as e:
        purpleair_keys.decrypt(token)
    assert e.value.code == "encryption_key_changed"


def test_missing_or_invalid_encryption_key(monkeypatch):
    monkeypatch.setattr(settings, "data_encryption_keys", "")
    assert purpleair_keys.encryption_ready() is False
    with pytest.raises(PurpleAirKeyError) as e:
        purpleair_keys.encrypt("x")
    assert e.value.code == "encryption_key_missing"
    monkeypatch.setattr(settings, "data_encryption_keys", "not-a-fernet-key")
    with pytest.raises(PurpleAirKeyError) as e:
        purpleair_keys.encrypt("x")
    assert e.value.code == "encryption_key_invalid"


def test_hint_is_the_last_four():
    assert purpleair_keys.hint("ABCDEFGH1234") == "1234"
