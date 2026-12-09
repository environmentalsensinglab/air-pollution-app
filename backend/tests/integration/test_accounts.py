"""Accounts end to end: login, lockout, invitations, password reset and change."""

from datetime import timedelta

import pytest
from sqlalchemy import func, select

from app.core.config import settings
from app.core.security import hash_password
from app.core.time import now_utc
from app.models.user import AuditLog, OneTimeCode, User, UserSession

pytestmark = pytest.mark.integration

PASSWORD = "correct horse battery"


async def make_user(db, email="ada@example.org", role="researcher", password=PASSWORD, **extra):
    fields = dict(is_active=True, created_at=now_utc(), failed_login_attempts=0) | extra
    user = User(email=email, hashed_password=hash_password(password),
                full_name="Ada Lovelace", role=role, **fields)
    db.add(user)
    await db.commit()
    return user


async def login(client, email="ada@example.org", password=PASSWORD):
    return await client.post("/api/v1/auth/login", json={"email": email, "password": password})


def bearer(token):
    return {"Authorization": f"Bearer {token}"}


async def actions(db):
    return [a for (a,) in (await db.execute(select(AuditLog.action).order_by(AuditLog.id))).all()]


# --------------------------------------------------------------------- login

async def test_login_works_with_any_letter_case_and_opens_a_session(client, db):
    await make_user(db)
    r = await login(client, email="ADA@Example.org")
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["expires_in"] == settings.access_token_expire_hours * 3600
    assert body["user"]["role"] == "researcher"
    me = await client.get("/api/v1/auth/me", headers=bearer(body["access_token"]))
    assert me.status_code == 200 and me.json()["email"] == "ada@example.org"
    assert await actions(db) == ["login"]


async def test_wrong_password_and_unknown_account_answer_the_same(client, db):
    await make_user(db)
    wrong = await login(client, password="not the password")
    unknown = await login(client, email="nobody@example.org")
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json() == {"detail": "invalid_credentials"}


async def test_five_wrong_passwords_lock_the_account_even_for_the_right_one(client, db):
    user = await make_user(db)
    codes = [(await login(client, password=f"wrong {i}")).status_code for i in range(5)]
    assert codes == [401, 401, 401, 401, 423]
    assert (await login(client)).status_code == 423
    await db.refresh(user)
    assert user.locked_until is not None
    assert "account_locked" in await actions(db)


async def test_lock_ends_after_its_time(client, db):
    await make_user(db, locked_until=now_utc() - timedelta(seconds=1))
    assert (await login(client)).status_code == 200


async def test_too_many_attempts_for_one_address_are_rate_limited(client, db):
    codes = [(await login(client, email="spray@example.org", password="x")).status_code for _ in range(11)]
    assert codes[:10] == [401] * 10
    assert codes[10] == 429


async def test_deactivated_account_cannot_log_in(client, db):
    await make_user(db, is_active=False)
    assert (await login(client)).status_code == 401


# ------------------------------------------------------------------ sessions

async def test_logout_ends_the_token(client, db):
    await make_user(db)
    token = (await login(client)).json()["access_token"]
    assert (await client.post("/api/v1/auth/logout", headers=bearer(token))).status_code == 200
    assert (await client.get("/api/v1/auth/me", headers=bearer(token))).status_code == 401


async def test_expired_session_is_refused(client, db):
    await make_user(db)
    token = (await login(client)).json()["access_token"]
    session = (await db.execute(select(UserSession))).scalar_one()
    session.expires_at = now_utc() - timedelta(minutes=1)
    await db.commit()
    assert (await client.get("/api/v1/auth/me", headers=bearer(token))).status_code == 401


async def test_deactivating_an_account_stops_its_tokens(client, db):
    user = await make_user(db)
    token = (await login(client)).json()["access_token"]
    user.is_active = False
    await db.commit()
    assert (await client.get("/api/v1/auth/me", headers=bearer(token))).status_code == 401


async def test_garbage_token_is_refused(client):
    assert (await client.get("/api/v1/auth/me", headers=bearer("not.a.token"))).status_code == 401
    assert (await client.get("/api/v1/auth/me")).status_code == 401


async def test_revoke_another_device(client, db):
    await make_user(db)
    phone = (await login(client)).json()["access_token"]
    laptop = (await login(client)).json()["access_token"]
    listed = (await client.get("/api/v1/auth/sessions", headers=bearer(laptop))).json()
    assert len(listed) == 2
    other = next(s for s in listed if not s["is_current"])
    r = await client.post(f"/api/v1/auth/sessions/{other['id']}/revoke", headers=bearer(laptop))
    assert r.status_code == 200
    assert (await client.get("/api/v1/auth/me", headers=bearer(phone))).status_code == 401
    assert (await client.get("/api/v1/auth/me", headers=bearer(laptop))).status_code == 200


async def test_cannot_revoke_someone_elses_session(client, db):
    await make_user(db)
    await make_user(db, email="eve@example.org")
    ada = (await login(client)).json()["access_token"]
    await login(client, email="eve@example.org")
    eve_session = (await db.execute(
        select(UserSession).join(User).where(User.email == "eve@example.org")
    )).scalar_one()
    r = await client.post(f"/api/v1/auth/sessions/{eve_session.id}/revoke", headers=bearer(ada))
    assert r.status_code == 404


# --------------------------------------------------------------------- roles

async def test_researcher_cannot_use_admin_endpoints(client, db):
    await make_user(db)
    token = (await login(client)).json()["access_token"]
    assert (await client.get("/api/v1/admin/users", headers=bearer(token))).status_code == 403


async def test_role_is_read_from_the_database_on_every_request(client, db):
    user = await make_user(db, role="admin")
    token = (await login(client)).json()["access_token"]
    assert (await client.get("/api/v1/admin/users", headers=bearer(token))).status_code == 200
    user.role = "researcher"
    await db.commit()
    assert (await client.get("/api/v1/admin/users", headers=bearer(token))).status_code == 403


async def test_must_change_password_blocks_everything_else(client, db):
    await make_user(db, role="admin", must_change_password=True)
    token = (await login(client)).json()["access_token"]
    r = await client.get("/api/v1/admin/users", headers=bearer(token))
    assert r.status_code == 403 and r.json()["detail"] == "password_change_required"
    r = await client.post("/api/v1/auth/password", headers=bearer(token), json={
        "current_password": PASSWORD, "new_password": "a brand new secret",
    })
    assert r.status_code == 200, r.text
    assert (await client.get("/api/v1/admin/users", headers=bearer(token))).status_code == 200


# --------------------------------------------------------------- invitations

async def invite(client, admin_token, email="grace@example.org", role="researcher"):
    return await client.post("/api/v1/admin/users/invite", headers=bearer(admin_token), json={
        "email": email, "full_name": "Grace Hopper", "role": role, "organization": "BGU",
    })


async def test_invitation_from_email_to_first_login(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]

    r = await invite(client, admin, email="Grace@Example.org")
    assert r.status_code == 201, r.text
    assert r.json()["status"] == "invited"
    assert outbox[-1][0] == "grace@example.org"
    token = outbox.link_token("invite")

    # Not usable for login yet.
    assert (await login(client, email="grace@example.org", password="")).status_code == 422
    assert (await login(client, email="grace@example.org", password="anything at all")).status_code == 401

    info = await client.get("/api/v1/auth/invitation", params={"token": token})
    assert info.status_code == 200 and info.json()["full_name"] == "Grace Hopper"

    short = await client.post("/api/v1/auth/invitation/accept", json={"token": token, "password": "short"})
    assert short.status_code == 400 and short.json()["detail"] == "too_short"

    accepted = await client.post("/api/v1/auth/invitation/accept",
                                 json={"token": token, "password": "a long enough secret"})
    assert accepted.status_code == 200, accepted.text
    assert accepted.json()["user"]["role"] == "researcher"

    # The link works once.
    again = await client.post("/api/v1/auth/invitation/accept",
                              json={"token": token, "password": "another long secret"})
    assert again.status_code == 410
    assert (await client.get("/api/v1/auth/invitation", params={"token": token})).status_code == 410

    assert (await login(client, email="grace@example.org", password="a long enough secret")).status_code == 200
    users = {u["email"]: u for u in (await client.get("/api/v1/admin/users", headers=bearer(admin))).json()}
    assert users["grace@example.org"]["status"] == "active"
    assert {"user_invited", "invitation_accepted"} <= set(await actions(db))


async def test_inviting_again_replaces_the_old_link(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]
    await invite(client, admin)
    first = outbox.link_token("invite")
    await invite(client, admin)
    second = outbox.link_token("invite")
    assert first != second
    assert (await client.get("/api/v1/auth/invitation", params={"token": first})).status_code == 410
    assert (await client.get("/api/v1/auth/invitation", params={"token": second})).status_code == 200


async def test_inviting_an_active_account_is_refused(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    await make_user(db, email="grace@example.org")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]
    r = await invite(client, admin, email="GRACE@example.org")
    assert r.status_code == 409 and r.json()["detail"] == "account_exists"
    assert outbox == []


async def test_expired_invitation_is_refused(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]
    await invite(client, admin)
    token = outbox.link_token("invite")
    code = (await db.execute(select(OneTimeCode))).scalar_one()
    code.expires_at = now_utc() - timedelta(seconds=1)
    await db.commit()
    assert (await client.get("/api/v1/auth/invitation", params={"token": token})).status_code == 410


async def test_codes_are_stored_hashed(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]
    await invite(client, admin)
    token = outbox.link_token("invite")
    stored = (await db.execute(select(OneTimeCode.code_hash))).scalar_one()
    assert token not in stored and len(stored) == 64


# ------------------------------------------------------------ password reset

async def test_reset_by_email_ends_every_session(client, db, outbox):
    await make_user(db)
    old = (await login(client)).json()["access_token"]

    r = await client.post("/api/v1/auth/password-reset/request", json={"email": "ADA@example.org"})
    assert r.status_code == 202
    token = outbox.link_token("reset-password")

    r = await client.post("/api/v1/auth/password-reset/confirm",
                          json={"token": token, "password": "my new password"})
    assert r.status_code == 200, r.text
    fresh = r.json()["access_token"]

    assert (await client.get("/api/v1/auth/me", headers=bearer(old))).status_code == 401
    assert (await client.get("/api/v1/auth/me", headers=bearer(fresh))).status_code == 200
    assert (await login(client)).status_code == 401
    assert (await login(client, password="my new password")).status_code == 200
    again = await client.post("/api/v1/auth/password-reset/confirm",
                              json={"token": token, "password": "yet another password"})
    assert again.status_code == 410


async def test_reset_for_unknown_address_looks_the_same_and_sends_nothing(client, db, outbox):
    r = await client.post("/api/v1/auth/password-reset/request", json={"email": "nobody@example.org"})
    assert r.status_code == 202
    assert r.json() == {"message": "if_account_exists_email_sent"}
    assert outbox == []


async def test_reset_emails_are_capped_per_address(client, db, outbox):
    await make_user(db)
    for _ in range(5):
        r = await client.post("/api/v1/auth/password-reset/request", json={"email": "ada@example.org"})
        assert r.status_code == 202
    assert len(outbox) == 3


async def test_reset_unlocks_a_locked_account(client, db, outbox):
    await make_user(db, locked_until=now_utc() + timedelta(minutes=20), failed_login_attempts=0)
    await client.post("/api/v1/auth/password-reset/request", json={"email": "ada@example.org"})
    token = outbox.link_token("reset-password")
    r = await client.post("/api/v1/auth/password-reset/confirm",
                          json={"token": token, "password": "my new password"})
    assert r.status_code == 200, r.text
    assert (await login(client, password="my new password")).status_code == 200


# ----------------------------------------------------------- password change

async def test_password_change_logs_out_other_devices_only(client, db):
    await make_user(db)
    here = (await login(client)).json()["access_token"]
    there = (await login(client)).json()["access_token"]
    r = await client.post("/api/v1/auth/password", headers=bearer(here), json={
        "current_password": PASSWORD, "new_password": "a different secret",
    })
    assert r.status_code == 200, r.text
    assert (await client.get("/api/v1/auth/me", headers=bearer(here))).status_code == 200
    assert (await client.get("/api/v1/auth/me", headers=bearer(there))).status_code == 401


@pytest.mark.parametrize("current,new,code", [
    ("wrong current", "a different secret", "wrong_password"),
    (PASSWORD, PASSWORD, "same_password"),
    (PASSWORD, "short", "too_short"),
    (PASSWORD, "ada@example.org", "same_as_email"),
])
async def test_password_change_rules(client, db, current, new, code):
    await make_user(db)
    token = (await login(client)).json()["access_token"]
    r = await client.post("/api/v1/auth/password", headers=bearer(token),
                          json={"current_password": current, "new_password": new})
    assert r.status_code == 400 and r.json()["detail"] == code


async def test_audit_log_holds_no_addresses(client, db, outbox):
    await make_user(db, email="admin@example.org", role="admin")
    admin = (await login(client, email="admin@example.org")).json()["access_token"]
    await invite(client, admin)
    await login(client, email="admin@example.org", password="wrong")
    rows = (await db.execute(select(AuditLog))).scalars().all()
    assert rows
    for row in rows:
        text = f"{row.action} {row.target_type} {row.details}"
        assert "@" not in text and "127.0.0.1" not in text
    assert (await db.execute(select(func.count()).select_from(AuditLog))).scalar() == len(rows)
