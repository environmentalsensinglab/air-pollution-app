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

Stack: FastAPI, async SQLAlchemy and asyncpg, Alembic (current head `a7b8c9d0e1f2`), Postgres 15, Redis, Celery with RedBeat, Caddy (automatic HTTPS), Docker Compose (`docker-compose.prod.yml`), GitHub Actions CI (`backend` and `mobile` jobs). Flutter 3.38, Provider, flutter_map, fl_chart. Place search uses MapTiler.

Guides in this repo: `README.md` (run and test), `GO_LIVE_GUIDE.md` (the steps to production, in order, and where every secret is kept), `SUPERVISOR_PURCHASES.md` (what the supervisor buys and how), `LAB_PRODUCTION_GUIDE.md` (the detailed reference: accounts, hosting, backups, costs, handover to the lab), `MOBILE_PUBLISHING.md` (app stores), `EMAIL_TO_UNIVERSITY.md` and `SUPERVISOR_CHECKLIST.md` (what we need from the university and from the supervisor).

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
- **Researchers vs regular users:** regular users (no login) see the map, graphs and table of visible sensors with processed values, **including the A and B channel values and EPA-corrected PM2.5** (owner decision, December 2026). Researchers also get an Explorer with CF=1 values, particle counts, raw housing temperature and humidity, per-channel temperature and humidity, confidence, flags, WiFi signal and uptime, plus CSV and JSON export (audited, rate limited, row capped) and a ready-to-run download script. Admins also manage keys, areas, users, sensor hiding and renaming, settings, system status and the audit log.
- **One lab account** (for example a lab Gmail) is the app's first admin, the SMTP sender (App Password, port 587), and the owner of the GitHub organisation and the outside services. The supervisor keeps its recovery codes and is a second owner of the GitHub organisation. Steps 7a to 7c are built with console emails and a placeholder admin; the real address is set with one command later.
- **No write API for readings:** the poller is the only writer. `POST /readings/` and `/readings/bulk` were removed (CSV export only reads).
- **Home place is per device:** the public dashboard (step 5) remembers a home point or sensor on the device itself, with no account.

## 4. Roadmap (v3)

Done and merged: Phases 0 to 6 (data accuracy, map and colors, graphs and table, Hebrew and RTL, search, polling boxes, caching), Phase 2 (lab guide), Phase 8 (privacy policy, terms, accessibility statement), Phase 9 (Notebook design), Step 0 (university email and supervisor checklist), Step 0.5 (search and security fixes, PR #17).

**Step 0.5: search fix and security fixes (`fix-search-and-security`)**: merged.
- Place search: MapTiler returns nothing when `country` is sent, so search is limited by a bounding box (`SEARCH_BBOX`) instead; empty answers are no longer cached for a day.
- Hidden sensors, and sensors outside every active box, are filtered from every public endpoint. The unused raw endpoints (`/readings/latest`, `/readings/sensor/{id}`, `/map/sensors-in-bounds`) and the write endpoints are removed.
- Public readings carry only the public fields (`PUBLIC_READING_FIELDS`); `serialize_reading(full=True)` keeps the rest for 7b.
- Public status pages no longer show raw errors; `/` no longer shows the environment; the client IP is no longer read from headers a client can forge.
- The scripts that contained PurpleAir keys, `utilities/` and `run_poller.py` are deleted. Dev Postgres and Redis listen on 127.0.0.1 only. `.env.example`, README (macOS) and the lab guide's dump steps are corrected.

**Step 1: Phase 7a, accounts foundation: two PRs, backend (`phase-7a-auth`) then Flutter (`phase-7a-auth-app`)**. Done: backend PR #18, app PR #19.
- Audit result: the current auth code cannot work (every authenticated request returns 401 because of naive vs aware datetimes). The hidden-sensor and per-channel leaks were closed in step 0.5.
- Also: no email addresses or IPs in login logs; session, lockout and password settings read from the configuration (12-hour sessions); `create_admin.py --email`.
- Backend as built: invite-only accounts with roles `admin` and `researcher`; 12-hour sessions whose token carries no role (read from the database on each request); bcrypt; lockout after 5 wrong passwords for 30 minutes; invitation and **password reset by email** (single-use links, stored only as a keyed hash); password change logs out the other devices; `audit_log` without IPs; no IP or device stored on sessions; Redis fixed-window rate limits keyed by a hash of the IP or email (allowed if Redis is down); `create_admin.py --email` (`--reset-password`); `/api/v1/auth/*` and `/api/v1/admin/users` (list, invite); maintenance purges sessions 30 days after they end, links 7 days after use or expiry, audit rows after a year. Integration tests in `backend/tests/integration` run against Postgres when `TEST_DATABASE_URL` is set, and always in CI.
- Planned: `now_utc()` replacing about 47 `utcnow()` sites; migration (role constraint, unique lower(email), `must_change_password`, `deactivated_at`, `one_time_codes`, `audit_log`); `require_role` that reads the role from the database; Redis-backed rate limits on login and later export; invite flow and password change; `mailer.py` with console and SMTP backends; maintenance purge of expired sessions, codes and old audit rows; delete dead code (alerts, monitored sensors, `load_csv.py` and `services/ingestion.py` with pandas, the notebook, the empty `uv.lock`); Postgres service in CI with migrations-based integration tests.
- Flutter as built: `AuthProvider` (token in memory; on the web also in the tab's sessionStorage, so a reload keeps the login and closing the tab ends it); login, forgot password, change password, logged-in devices (log out another device); pages for the emailed links `/invite?token=` and `/reset-password?token=` (the token leaves the address bar once used); an Account section on About (at the top when logged in, above Legal for visitors). Server error codes are translated in English and Hebrew. Clearer input error styling in the theme.
- Update the privacy policy and accessibility text in both languages.

**Step 2: Phase 7b, researcher explorer and export: two PRs, backend and script (`phase-7b-researcher`, merged) then the Research screen (`phase-7b-researcher-app`, merged)**.
- Owner's decisions: exports are streamed with no row cap, 20 per hour per account, each in the activity log; CSV has `timestamp_utc` and `timestamp_local`; the script fetches from PurpleAir without asking about points, and only for what our database lacks.
- Backend as built: `/research/fields` (59 columns with units and their PurpleAir source or formula), `/research/sensors`, `/research/coverage` (periods held, split at gaps over 30 minutes), `/research/readings` (preview), `/research/export` (CSV with BOM and `#` header, or JSON), `/research/script`. Researchers see hidden sensors too. Averaging choices match PurpleAir (raw, 10m, 30m, 1h, 6h, 1d); `6h` was added to the shared buckets. Per-reading fields (statuses, flags, confidence) only with raw. `ORGANIZATION_NAME` is credited in exports.
- Script (`backend/app/services/scripts/download_air_quality.py`, standard library only): our database for every held period; PurpleAir for unknown sensors, gaps before, between and after, and `extra_fields`; edges snapped to whole averaging intervals so nothing appears twice; PurpleAir paged by its window limits with retries; the PurpleAir key goes only to PurpleAir. Its formulas (AQI, EPA correction, temperature and humidity estimates) are tested against the server's.
- App as built: a Research tab (between Graphs and About) shown only to logged-in researchers and admins. Sensor picker with search, coverage dates and a hidden mark; PurpleAir sensors we don't hold can be added by number (script only). Whole days with presets (7 days, 30 days, all the data we hold); averaging; Israel time or UTC; columns grouped as in the catalog (per-reading ones only with every reading); extra PurpleAir fields for the script. Preview: a chart of one column per sensor and a table. Downloads: the app asks `POST /research/download-link` for a link valid 2 minutes for that account and choice (a signed token, nothing stored), and the browser saves the file itself, so large exports never sit in the app's memory. The account is checked again when the link is opened; rate limit and activity log apply as for `/export`. Downloads work on the website; the phone builds say so.
- Not done, left for later: the extra raw fields in the sensor sheet for researchers (the plan's last 7b item). The column descriptions stay in the file header (English) rather than the app.
- Original plan: `/research/*` endpoints (field catalog, coverage per sensor, raw readings with column picker, averaging from raw to 1 day, streamed CSV and JSON export with BOM, units, method note, attribution, audit entry), plus an Explorer screen. **Download script:** `/research/script` returns a ready-to-run Python script with the researcher's filters (sensors, dates, columns, averaging). It takes from our database whatever it holds; anything missing (sensors we don't poll, added by PurpleAir index; columns we don't store; dates before our coverage) comes straight from PurpleAir's history API with the researcher's own PurpleAir key, asked at run time and never sent to our server. One CSV with a `source` column.

**Step 3: Phase 7c, admin: two PRs, backend (`phase-7c-admin`, merged as PR #22) then the admin screens (`phase-7c-admin-app`, in review)**. Owner's decisions: an Admin tab (admins only) opening an admin home with a status summary and the sections; backend first, then the app.
- Backend as built: `/api/v1/admin/*` for users (role, deactivate and restore; nobody changes their own account, so an admin always remains), PurpleAir keys (live check against PurpleAir `/v1/keys`, must be a read key; encrypted with MultiFernet from `DATA_ENCRYPTION_KEYS`; one active at a time; the poller resolves the key on every run, falling back to `PURPLEAIR_API_KEY`), polling areas (estimate from PurpleAir before saving: sensors inside and sensors x 55 fields x polls per month as an upper bound; at most 2 degrees each way; pause, resume, delete), sensors (rename, hide; the public list cache is cleared), settings (polling interval; retention, lowering it needs a 6-digit code emailed to the admin, 15 minutes, 5 attempts), system status (heartbeat, recent polls, failures, database and Redis size, remaining PurpleAir points from `/v1/organization`), and the activity log (filters, paging). The unused key-rotation tables from the first schema were dropped (migration `a7b8c9d0e1f2`).
- App as built: an Admin tab (between Research and About) shown only to admins. Its home shows a status summary (data collection, sensors, active areas, failed polls, the key in use) and seven sections: system status (heartbeat, recent polls, sizes, remaining PurpleAir points); users (invite with role, invite again, make admin or researcher, deactivate with confirmation, restore; your own row is read-only); PurpleAir keys (add with a live check, use, stop using, check again, delete; only the last 4 characters shown); polling areas (list with pause, resume, delete; an editor that is map-first: "go to a place" search moves the map and offers the place's outline as the area, two taps set opposite corners, the size in km is shown, and typing the four coordinates is an option behind "type coordinates instead"; then "check sensors and cost" and save); sensors (search, rename for the map, hide); settings (interval chips from 2 to 60 minutes; retention in days, with the emailed code dialog when lowering); activity log (filter by action, load more, details in words in both languages).
- Fixed on the way: CORS allowed no `PATCH`, so changing a user, an area or a sensor failed in the browser (the tests don't go through one); a test now checks every method the API uses is allowed. The area map is kept out of the semantics tree: with semantics on (screen readers, and some browsers turn it on) Flutter web turns a click into a tap at the map's centre. **Step 5's long-press to set a home place on the map needs the same care.**
- **Points warning:** by the upper estimate, 17 sensors x 55 fields every 5 minutes is about 8 million points a month, above PurpleAir's free 1 million. Check the real use on the status page (remaining points) or PurpleAir's dashboard before adding areas; trimming the field list or a longer interval are the levers.
- Original plan: invite researchers (email from the lab account); encrypted PurpleAir key management (MultiFernet, live validation, activate or deactivate, poller resolves the active key from the database before claiming boxes, so no restart); polling areas drawn on the map or typed, with the sensor count and estimated PurpleAir points per month shown before saving, then polled permanently; users, sensor hide and rename, settings, system status, audit log. **Show the admin screen layout to the owner before building.**

**Step 4: performance (`phase-p-performance`)**: measure first, then cache serialized bytes and warm the cache in the poller, ETag and 304, compression and HTTP/3, preconnect for MapTiler, stop polling `/boxes` every minute, covering index for the aggregate query, Postgres and Redis tuning, poller batching. Report before and after.

**Step 5: public dashboard, install guide, responsive layout and PWA (`phase-r-dashboard-pwa`)**: **show the owner a dashboard layout before building.** A Home tab opened first on phones: a home place saved on the device (a point, interpolated with the map's IDW, or one sensor); current AQI, PM2.5, temperature and humidity there; the nearest sensors; today's average; "this hour over the past week" with an hour picker, a day picker for the past month, days that can be left out of the average, and a quiet hint suggesting to leave out an unusual day (robust z-score). Past measured data only, no forecast; it uses the existing `/readings/aggregate`. An "add to home screen" guide on phone browsers (Android install button, iOS Share steps), shown until dismissed. Then: remove `orientation: portrait-primary` from the manifest, viewport and Apple meta tags, 180 px icon, adaptive breakpoints (compact, phone, medium, expanded), `SafeArea`, hinge handling, larger touch targets, overflow tests across widths and text scales.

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

- Delete the three old PurpleAir keys on develop.purpleair.com (they start `F81C`, `FBAC` and `9BC1`; they stay readable in git history). Put the new key in every `backend/.env` (Mac and Windows).
- The repository will be **public** (owner's decision). Before it is made public: the three PurpleAir keys above must be deleted, and the MapTiler key that was in `constants.dart` until `public-repo-safety` must be replaced by a new one (it stays readable in git history). The new key goes into each computer's git-ignored `mobile/dart_defines.json`. CI's `secrets` job (gitleaks) now fails on any new key in a commit or tracked file.
- Restrict the MapTiler keys to allowed origins in the MapTiler dashboard, where the plan allows it.
- Create the lab account (2-Step Verification, an App Password for SMTP, recovery codes with the supervisor).
- Supervisor: buy the domain, approve the budget, send the university email, provide the admin email and researcher list, export policy, lab legal details.
- Hebrew wording and legal text still need a native and legal review.
- Lab details for the legal pages (`ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`) are not set yet.
- Confirm whether Eilat will be a second polling area (only Modiin is polled today).
