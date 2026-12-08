# Handover: where the project stands

Written for a new person or a new Claude session picking this up. No secrets in this file.

## 1. What this is

**Air Quality Monitor**: a Flutter app (web, Android, iOS) and a FastAPI backend that show real-time air quality from public PurpleAir community sensors, currently around Modiin, Israel. It belongs to a university environmental engineering lab. The goal is a production-ready app that the **lab owns and runs**, not one developer.

How it works:
1. A background worker asks PurpleAir for every outdoor sensor inside each configured area ("polling box") every 5 minutes and stores every reading in PostgreSQL.
2. The API (FastAPI, Redis cache) serves the readings and computes AQI (US EPA 2024 breakpoints). The headline is the real-time PM2.5 value; the 10-minute average is served beside it.
3. Temperature and humidity are estimated from the sensor's internal readings (Lance Wallace formulas, stored as generated columns).
4. Each sensor has a health state (ok, degraded, unreliable, stale, offline) with reason codes.
5. The app draws a map with sensor markers and an interpolated surface, a sensor list, a table and history graphs, in English and Hebrew (right-to-left), with a light and a dark theme.

Key numbers: about 18 sensors today (designed for 35 to 50); about 720 bytes per reading, so about 1.4 GB per year for 18 sensors and about 3.8 GB per year for 50; a Postgres container on the same server is enough.

Stack: FastAPI, async SQLAlchemy and asyncpg, Alembic (current head `e5f6a7b8c9d0`), Postgres 15, Redis, Celery with RedBeat, Caddy (automatic HTTPS), Docker Compose (`docker-compose.prod.yml`), GitHub Actions CI (`backend` and `mobile` jobs). Flutter 3.38, Provider, flutter_map, fl_chart. Place search uses MapTiler.

Guides in this repo: `README.md` (run and test), `LAB_PRODUCTION_GUIDE.md` (accounts, hosting, backups, costs, handover to the lab), `MOBILE_PUBLISHING.md` (app stores), `EMAIL_TO_UNIVERSITY.md` and `SUPERVISOR_CHECKLIST.md` (what we need from the university and from the supervisor).

## 2. Working method

- One branch and one PR per step. The owner merges on GitHub; **nothing merges without their OK**. `main` is protected and CI (`backend`, `mobile`) must pass.
- Start each step with a message listing the owner's own tasks. Ask with concrete options when a choice is theirs.
- Verify in the browser, run the tests, then give the PR link and how to try it.
- After a merge the owner runs `git pull` and restarts the API and Flutter terminals.
- Update the roadmap below at the end of each step.

## 3. Decisions already made

- **Test hosting:** Hetzner Cloud VPS (CX23, about 6 EUR per month plus backups). Moves to the university later by restoring one database dump.
- **Domain:** the supervisor buys it in the lab's name. Until then a free temporary name (DuckDNS) with automatic HTTPS. An installed home-screen app must be reinstalled once when the real domain arrives.
- **Accounts (Phase 7):** invitation only, password login, 12-hour sessions, no self-registration. Emailed one-time codes only for risky admin actions (delete a key, area or user; lower retention). **One administrator at launch is enough** (the last admin can never be deleted or demoted).
- **Email:** build now with console emails (codes and invitation links printed in the server log). One setting switches to real SMTP later. The first admin is created from the command line.
- **Order:** Phase 7 (accounts, researcher tools, admin) first, then deploy.
- **Phone and foldables:** the cover screen of a flip phone must work (down to about 280 dp); wide or unfolded screens get side navigation and a two-column layout.
- **Researchers vs regular users:** regular users (no login) see the map, graphs and table of visible sensors with processed values. Researchers also get an Explorer with raw channels (A and B), CF=1 values, particle counts, raw housing temperature and humidity, EPA-corrected PM2.5, pressure, confidence, WiFi signal and uptime, plus CSV and JSON export (audited, rate limited, row capped). Admins also manage keys, areas, users, sensor hiding and renaming, settings, system status and the audit log.

## 4. Roadmap (v3)

Done and merged: Phases 0 to 6 (data accuracy, map and colors, graphs and table, Hebrew and RTL, search, polling boxes, caching), Phase 2 (lab guide), Phase 8 (privacy policy, terms, accessibility statement), Phase 9 (Notebook design), Step 0 (university email and supervisor checklist).

**Step 1: Phase 7a, accounts foundation (`phase-7a-auth`)**
- Audit result: the current auth code cannot work (every authenticated request returns 401 because of naive vs aware datetimes), and some endpoints leak hidden sensors and per-channel data.
- Backend: `now_utc()` replacing about 47 `utcnow()` sites; migration (role constraint, unique lower(email), `must_change_password`, `deactivated_at`, `one_time_codes`, `audit_log`); `require_role` that reads the role from the database; Redis-backed rate limits on login and later export; invite flow and password change; `mailer.py` with console and SMTP backends; maintenance purge of expired sessions, codes and old audit rows; close the hidden-sensor and per-channel leaks; delete dead code (alerts, monitored sensors, `run_poller.py`, old scripts); Postgres service in CI with migrations-based integration tests.
- Flutter: auth provider, login, accept-invite and change-password screens, an Account section on the About tab.
- Update the privacy policy and accessibility text in both languages.

**Step 2: Phase 7b, researcher explorer and export (`phase-7b-researcher`)**: `/research/*` endpoints (extended field whitelist, raw readings with column picker, streamed CSV and JSON export with BOM, units, method note, attribution, audit entry), plus an Explorer screen.

**Step 3: Phase 7c, admin (`phase-7c-admin`)**: encrypted PurpleAir key management (MultiFernet, live validation, activate or deactivate, poller resolves the active key from the database before claiming boxes), areas, users, sensor hide and rename, settings, system status, audit log. **Show the admin screen layout to the owner before building.**

**Step 4: performance (`phase-p-performance`)**: measure first, then cache serialized bytes and warm the cache in the poller, ETag and 304, compression and HTTP/3, preconnect for MapTiler, stop polling `/boxes` every minute, covering index for the aggregate query, Postgres and Redis tuning, poller batching. Report before and after.

**Step 5: responsive layout and PWA (`phase-r-responsive`)**: remove `orientation: portrait-primary` from the manifest, viewport and Apple meta tags, 180 px icon, adaptive breakpoints (compact, phone, medium, expanded), `SafeArea`, hinge handling, larger touch targets, overflow tests across widths and text scales.

**Step 6: tester deployment on Hetzner (`phase-d-deploy`)**: server setup script, nightly backup to external storage with a restore test, `deploy.yml`, production environment template, database import, uptime monitor, tester one-pager in English and Hebrew.

**Step 7: app stores (later)**: replace the placeholder app ID (`com.example.mobile`), Android signing, iOS privacy manifest, store listings in English and Hebrew. Android first, then iOS. Needs a D-U-N-S number and organization accounts (Google 25 USD once; Apple 99 USD per year, possible fee waiver).

**Phase 10 cleanup** as a last small PR: stale `docs/`, dependency drift, `CURRENT_STATUS.md` (outdated), dead `.env` keys.

## 5. Risks to keep in mind

- Phase 7 touches every authenticated path and the poller. Back up the database before running migrations.
- The privacy policy is live: any change to what is stored must update the text in both languages in the same PR.
- Hidden sensors and per-channel data must be closed off server-side in 7a, otherwise "hide" and "researcher-only" are cosmetic.
- Changing the domain after phones installed the web app, or after a store release, forces reinstalls or app updates.
- Hetzner prices and plans changed in 2026: confirm on the order page.

## 6. Open items on the owner's side

- Rotate the PurpleAir keys that were committed in old scripts (they are in git history); the scripts are deleted in step 7a.
- Supervisor: buy the domain, approve the budget, send the university email, provide the admin email and researcher list, export policy, lab legal details.
- Hebrew wording and legal text still need a native and legal review.
- Lab details for the legal pages (`ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`) are not set yet.
- Confirm whether Eilat will be a second polling area (only Modiin is polled today).
