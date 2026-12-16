# Handover: where the project stands

Written for a new person or a new Claude session picking this up. No secrets in this file.

## 1. What this is

**Air Quality Monitor**: a Flutter app (web, Android, iOS) and a FastAPI backend that show real-time air quality from public PurpleAir community sensors, currently around Modiin, Israel. It belongs to a university environmental engineering lab. The goal is a production-ready app that the **lab owns and runs**, not one developer.

How it works:
1. A background worker asks PurpleAir for every outdoor sensor inside each configured area ("polling box") every 5 minutes and stores every reading in PostgreSQL.
2. The API (FastAPI, Redis cache) serves the readings and computes AQI (US EPA 2024 breakpoints). The headline is the real-time PM2.5 value; the 10-minute average is served beside it.
3. Temperature and humidity are estimated from the sensor's internal readings (Lance Wallace formulas, stored as generated columns).
4. Each sensor has a health state (ok, degraded, unreliable, stale, offline) with reason codes.
5. The app opens on a Home tab with the air at the visitor's own place (saved on the device), and has a map with sensor markers and an interpolated surface, a table (the sensor list now, history per sensor) and history graphs, in English and Hebrew (right-to-left), with a light and a dark theme. It is meant to be added to a phone's home screen from the browser.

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

**Step 3: Phase 7c, admin: two PRs, backend (`phase-7c-admin`, merged as PR #22) then the admin screens (`phase-7c-admin-app`, merged as PR #23)**. Owner's decisions: an Admin tab (admins only) opening an admin home with a status summary and the sections; backend first, then the app.
- Backend as built: `/api/v1/admin/*` for users (role, deactivate and restore; nobody changes their own account, so an admin always remains), PurpleAir keys (live check against PurpleAir `/v1/keys`, must be a read key; encrypted with MultiFernet from `DATA_ENCRYPTION_KEYS`; one active at a time; the poller resolves the key on every run, falling back to `PURPLEAIR_API_KEY`), polling areas (estimate from PurpleAir before saving: sensors inside and sensors x 55 fields x polls per month as an upper bound; at most 2 degrees each way; pause, resume, delete), sensors (rename, hide; the public list cache is cleared), settings (polling interval; retention, lowering it needs a 6-digit code emailed to the admin, 15 minutes, 5 attempts), system status (heartbeat, recent polls, failures, database and Redis size, remaining PurpleAir points from `/v1/organization`), and the activity log (filters, paging). The unused key-rotation tables from the first schema were dropped (migration `a7b8c9d0e1f2`).
- App as built: an Admin tab (between Research and About) shown only to admins. Its home shows a status summary (data collection, sensors, active areas, failed polls, the key in use) and seven sections: system status (heartbeat, recent polls, sizes, remaining PurpleAir points); users (invite with role, invite again, make admin or researcher, deactivate with confirmation, restore; your own row is read-only); PurpleAir keys (add with a live check, use, stop using, check again, delete; only the last 4 characters shown); polling areas (list with pause, resume, delete; an editor that is map-first: "go to a place" search moves the map and offers the place's outline as the area, two taps set opposite corners, the size in km is shown, and typing the four coordinates is an option behind "type coordinates instead"; then "check sensors and cost" and save); sensors (search, rename for the map, hide); settings (interval chips from 2 to 60 minutes; retention in days, with the emailed code dialog when lowering); activity log (filter by action, load more, details in words in both languages).
- Fixed on the way: CORS allowed no `PATCH`, so changing a user, an area or a sensor failed in the browser (the tests don't go through one); a test now checks every method the API uses is allowed. The area map is kept out of the semantics tree: with semantics on (screen readers, and some browsers turn it on) Flutter web turns a click into a tap at the map's centre. **Step 5's long-press to set a home place on the map needs the same care.**
- **Points warning:** by the upper estimate, 17 sensors x 55 fields every 5 minutes is about 8 million points a month, above PurpleAir's free 1 million. Check the real use on the status page (remaining points) or PurpleAir's dashboard before adding areas; trimming the field list or a longer interval are the levers.
- Original plan: invite researchers (email from the lab account); encrypted PurpleAir key management (MultiFernet, live validation, activate or deactivate, poller resolves the active key from the database before claiming boxes, so no restart); polling areas drawn on the map or typed, with the sensor count and estimated PurpleAir points per month shown before saving, then polled permanently; users, sensor hide and rename, settings, system status, audit log. **Show the admin screen layout to the owner before building.**

**Step 4: performance (`phase-p-performance`, merged as PR #26)**. Measured on a copy of the database with a year of synthetic readings for 25 sensors (2.6 million rows, 1.8 GB), through the API:

| Request | Before | After |
|---|---|---|
| A year of one sensor, daily | 171 ms | 58 ms |
| 5 sensors, 30 days, hourly | 88 ms | 36 ms |
| The whole area, 7 days, hourly | 65 ms | 41 ms |
| The whole area, 30 days, daily | 155 ms | 96 ms |
| Sensor list | 2.2 ms (database) | 0.9 ms (ready-made in Redis) |
| Sensor list, unchanged since the app's last refresh | 3.2 KB | 294 bytes (304) |

- The `(sensor_id, timestamp)` unique index now carries the averaged columns (migration `b8c9d0e1f2a3`, 2 s on a year of data), so graphs read the index alone: 106,000 pages read for one sensor's year before, 1,300 after. The index grows from 181 to 262 MB per year at 25 sensors.
- The public sensor list is stored ready-encoded in Redis. The poller rebuilds it after each poll (15 minutes life); a copy built for a visitor lives 60 seconds; area and sensor changes by an admin drop it. `/sensors/with-readings` and `/boxes/` send a weak ETag with `Cache-Control: no-cache`, so browsers revalidate and get 304 by themselves. `/readings/aggregate` is encoded directly (FastAPI's generic encoder took longer than the query).
- The poller stores a poll in one transaction (about 70 statements and 17 commits before, at most 10 statements now).
- The app asks for the areas on the first load and then every 30 minutes, not every minute.
- Production: PostgreSQL sized for the 4 GB server, with `shm_size` 256 MB (a VACUUM failed with Docker's 64 MB on a year of data); Redis capped at 256 MB, evicting only keys that expire (never the task queue); HTTP/3 (UDP 443); `deploy/build-web.sh` builds from an empty folder and writes Brotli and gzip copies that Caddy serves (first visit about a quarter smaller: main.dart.js 1,128 KB gzip, 865 KB Brotli); preconnect to MapTiler.
- **Found on the way:** the web app downloaded Roboto and a Noto font from Google (fonts.gstatic.com) on every first visit, which the privacy policy doesn't list. The engine fetches Roboto unless the app ships a font of that name, and Noto for characters Rubik lacks (the direction marks, the activity log's arrows, the legend dot). Rubik is now also registered as "Roboto", and three 2 KB cuts of Noto fonts (SIL OFL) cover the rest. Checked in a browser: only MapTiler is contacted, in English and Hebrew.
- **PurpleAir points, measured:** each poll of the 17 sensors costs 1,195 points (about 70 per sensor), so polling every 5 minutes uses about 10.3 million points a month. The account in use has about 699 million. See the owner's decision below.
- Not done: the whole-area 30-day daily average is now limited by computing local days on the database (CPU), not by reading. Hourly and daily averages are now cached for 5 minutes (step 5).

**Step 5: public dashboard, install guide, responsive layout and PWA (`phase-r-dashboard-pwa`, in review)**. The layout was shown to the owner first (a design canvas of four phone screens).
- Owner's decisions: tabs are Home, Map, Table, Graphs, Research (logged in) and About, never more than six. The Sensors tab is merged into Table: "Current" is the sensor list (tap one for its details at the bottom), "History" is the table, with the sensor chosen by two menus (city, default the first; then the sensor) instead of every sensor on screen. The Admin tab is gone: administrators open the admin pages from "Admin options" inside Research. In Hebrew the day bars run right to left (oldest on the right). A home place can be a point or one sensor. "Use my location" reads the location once, saves that spot (rounded to about 10 m) and says the app will not follow the visitor; a location outside every monitored area is refused with the list of areas we cover. On the Graphs tab the values box sits at the chart's top left and moves to the top right while the pointer is under it. The install guide first asks the device (iPhone or iPad, Android, computer) and the browser (Safari, Chrome, other), guessed from the browser, then shows those steps.
- As built, Home: first visit shows the choices (my location, search, choose on the map, follow one sensor, or skip to the whole area). Choosing on the map is a map with a fixed pin and "Use this place" (no long press; the map is kept out of the semantics tree as on the area editor, and search is the accessible way). Then: the AQI, category, PM2.5, temperature and humidity at the place (blended like the map's surface: PM2.5 from the 5 nearest working sensors, AQI from the blend), the health sentence, today so far (hourly bars), "this hour on other days" (hour menu, past 7, 14 or 30 days, or one picked day of the past 30 showing its 24 hours; tap a day to leave it out; an unusual day is suggested for leaving out when its robust z-score, from the median and MAD with a 1 µg/m³ floor, is above 3.5 with at least 4 days of data), and the nearest 4 sensors with their distance. Wide screens put the history card beside the rest and use a side rail instead of the bottom bar.
- Privacy: the place stays on the device (`SharedPreferences`); the server gets only the ids of the nearest sensors, never the place or the location. Checked in a browser: no request carries the coordinates. Caddy now sends `Permissions-Policy: geolocation=(self)`. The privacy policy (both languages) describes the location, the place on the device, the 5-minute cache and how to forget the place.
- Backend: `/readings/aggregate` keeps hourly and daily answers in Redis for 5 minutes (the app asks for whole hours, so visitors near the same place share them) and answers with an ETag.
- PWA: the manifest no longer locks portrait; viewport (`viewport-fit=cover`), Apple meta tags and a 180 px icon; theme colours for light and dark; the install banner on Home (hidden for good with ✕ or "Don't show again"; the guide is also on About); Chrome and Edge get their own install dialog through `beforeinstallprompt`.
- **Found on the way:** in Hebrew, `<html dir="rtl">` pushed Flutter's accessibility nodes a screen width to the right, so a screen reader's touch exploration found nothing where the buttons are. `flutter-view` is now kept left to right (Flutter mirrors the Hebrew layout itself); the nodes line up in both languages.
- Tests: the place calculations, the unusual-day rule, the saved place, the user-agent guess and every install-step pair in both languages; Home at 280 to 1400 px and 1x and 2x text, English and Hebrew, light and dark; the install guide at 280 px and 2x; Table's two menus; admin options only for admins; the aggregate cache.
- Not done: hinge (foldable) handling beyond the breakpoints.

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

- **PurpleAir points: settled (December 2026).** The new lab account joins the lab's PurpleAir group account, which has about 699 million points and gets more on request; the app uses about 10.3 million a month (17 sensors every 5 minutes). If that ever changes, the levers are a longer interval (Research → Admin options → Settings; 10 minutes halves it) and fewer fields.
- Delete the three old PurpleAir keys on develop.purpleair.com (they start `F81C`, `FBAC` and `9BC1`; they stay readable in git history). Put the new key in every `backend/.env` (Mac and Windows).
- The repository will be **public** (owner's decision). Before it is made public: the three PurpleAir keys above must be deleted, and the MapTiler key that was in `constants.dart` until `public-repo-safety` must be replaced by a new one (it stays readable in git history). The new key goes into each computer's git-ignored `mobile/dart_defines.json`. CI's `secrets` job (gitleaks) now fails on any new key in a commit or tracked file.
- Restrict the MapTiler keys to allowed origins in the MapTiler dashboard, where the plan allows it.
- Create the lab account (2-Step Verification, an App Password for SMTP, recovery codes with the supervisor).
- Supervisor: buy the domain, approve the budget, send the university email, provide the admin email and researcher list, export policy, lab legal details.
- Hebrew wording and legal text still need a native and legal review.
- Lab details for the legal pages (`ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`) are not set yet.
- Confirm whether Eilat will be a second polling area (only Modiin is polled today).
