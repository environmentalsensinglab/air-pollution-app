# Air Quality Monitor

Real-time air quality map for Modiin, built on community [PurpleAir](https://www2.purpleair.com/) sensors. A FastAPI backend polls every outdoor PurpleAir sensor inside each configured area ("polling box") every 5 minutes; a Flutter app (web, Android, iOS) shows them on a map with AQI colors, an interpolated heatmap, a sensor list, data table and history graphs, in English and Hebrew.

```
PurpleAir API ──(every 5 min, one bounding-box request)──> Celery worker ──> PostgreSQL
                                                                               │
Flutter app (web / Android / iOS) <── FastAPI (Redis-cached, gzipped) ─────────┘
```

- **Sensors are discovered automatically**: every outdoor sensor inside an active polling box is polled and registered; there's no list to maintain. Boxes live in the database (the first one, "Modiin", is created from `PURPLEAIR_BBOX_*` when the database is set up; later they are managed by an admin).
- **AQI matches map.purpleair.com**: US EPA 2024 breakpoints applied to the real-time PM2.5 value (PurpleAir's "Now"); the 10-minute average and its AQI are served beside it. The Barkjohn EPA-corrected PM2.5 is stored and shown too, as supporting data only.
- **Freshness is explicit**: readings older than 15 min are flagged `stale` (greyed out, excluded from the heatmap); sensors silent for 24 h are hidden.

## Branch and PR workflow

`main` is protected: nothing is pushed to it directly. Every change goes through a branch and a pull request.

1. Create a branch from an up-to-date `main`: `git checkout main && git pull && git checkout -b phase-N-topic`.
2. Commit and push the branch, then open a pull request into `main`.
3. CI must pass (`backend` and `mobile` checks). Try the change locally, then merge.
4. Delete the branch after merging. To go back to a known-good state, use a tag such as `v1.0-baseline`.

## Local development

### One-time setup

Requires Python 3.11, Docker Desktop and Flutter 3.38 (the version CI uses).

```bash
python -m venv .venv                   # macOS: python3.11 -m venv .venv
.venv\Scripts\activate                 # macOS/Linux: source .venv/bin/activate
pip install -r backend/requirements.txt "pytest>=8" "pytest-asyncio>=0.23"
cp backend/.env.example backend/.env   # then set PURPLEAIR_API_KEY and SECRET_KEY
docker compose up -d                   # Postgres + Redis
cd backend
alembic upgrade head                   # create/upgrade the schema
python create_admin.py --email you@example.org   # first admin account
cd ../mobile
cp dart_defines.example.json dart_defines.json   # then paste your MapTiler key into it
```

`mobile/dart_defines.json` holds the app's build-time settings (the MapTiler key, and the API address if it isn't `127.0.0.1:8000`). Git ignores it, so your key stays on your computer; the code has no key of its own. Without it the map's background stays blank.

`create_admin.py` asks for a password (at least 10 characters). Run it again with another address to add or promote an admin, or with `--reset-password` to set a new password for an existing account. Log in from the app: About → Account (near the end of the page) → Staff and researcher login. Other people are invited by an admin (`POST /api/v1/admin/users/invite` until the admin screens arrive in 7c): with `EMAIL_BACKEND=console` (the default) the invitation and password-reset emails, links included, are printed in terminal 1 instead of being sent. Open the link in the browser where the app runs on port 8080 (`PUBLIC_APP_URL`).

**Before a migration on a database with data, back it up:**

```bash
docker compose exec -T postgres pg_dump -U air_user -Fc air_db > backup-$(date +%Y%m%d-%H%M).dump
alembic upgrade head
# to restore: docker compose exec -T postgres pg_restore -U air_user -d air_db --clean < backup-....dump
```

### Running (4 terminals, venv activated in the backend ones)

| Terminal | Directory | Command |
|---|---|---|
| 1 | `backend` | `python run_app.py` — API on http://127.0.0.1:8000 (docs at `/docs`) |
| 2 | `backend` | `celery -A app.workers.celery_app worker --loglevel=info --pool=solo` |
| 3 | `backend` | `celery -A app.workers.celery_app beat --loglevel=info` |
| 4 | `mobile` | `flutter run -d chrome --web-port 8080 --dart-define-from-file=dart_defines.json` |

(`docker compose up -d` from the repo root must be running first. Keep `--pool=solo` on macOS too: it avoids a known crash of forked worker processes there, and production runs one worker anyway. `--web-port 8080` keeps the app's origin inside the default `CORS_ORIGINS`; on another port the browser blocks the API calls.)

**macOS:** use `python3.11` (Apple's built-in `python3` is too old), `source .venv/bin/activate` in each backend terminal, and the same commands otherwise. If ports 5433 or 6379 are taken by a Homebrew Postgres or Redis, stop them with `brew services stop postgresql` / `brew services stop redis`.

Beat wakes every minute and polls each active area ("polling box") when it is due, so the first poll happens within a minute of starting beat and then every 5 minutes. To poll every box right now:

```bash
celery -A app.workers.celery_app call app.workers.celery_app.poll_purpleair
```

### Seeing the app on a phone

Most people will use the website on their phones and add it to the home screen, so check phone sizes often. Three ways, from quickest to most real:

**1. Phone sizes in Chrome on your computer (a quick look).** Open the app, press `F12` (Mac: `Cmd+Option+I`), then the phone-and-tablet icon (`Ctrl+Shift+M`, Mac: `Cmd+Shift+M`). Choose a phone at the top: try a small one (iPhone SE, 375 wide), a big one (iPhone 14 Pro Max, Pixel 7), both languages and dark mode. It shows the layout, but not the real fonts, the notch, the on-screen keyboard or touch.

**2. Your own phone on the same Wi-Fi (the real look).**

1. Find the computer's address on the network: Mac `ipconfig getifaddr en0`; Windows `ipconfig` (the "IPv4 Address" line). Say it is `192.168.1.20`.
2. In `backend/.env`, add `"http://192.168.1.20:8080"` to the `CORS_ORIGINS` list, then restart terminal 1.
3. In `mobile`, copy `dart_defines.json` to `dart_defines.phone.json` (also ignored by git) and set `"API_BASE_URL": "http://192.168.1.20:8000"` in the copy.
4. In terminal 4 run, instead of the usual command:

   ```bash
   flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080 --dart-define-from-file=dart_defines.phone.json
   ```

   If the computer asks whether to allow incoming connections, allow them (Windows: on private networks only).
5. On the phone, open `http://192.168.1.20:8080`. After a code change, press `r` in terminal 4 and reload the page on the phone.

If the map background is blank on the phone, your MapTiler key is limited to certain addresses: add `http://192.168.1.20:8080` in the MapTiler dashboard too. Your address can change when the router restarts; repeat steps 1 to 3 if the phone stops connecting.

You can add this page to the home screen to see the icon and name, but phones fully install a website as an app (its own window, no address bar) only over `https://`. Check that part on the real server during the pilot, or with option 3.

**3. The installed app, before there is a server (Android with a USB cable).** On the phone turn on Developer options and USB debugging, connect it, and open `chrome://inspect/#devices` in Chrome on the computer. Under "Port forwarding" add `8080` → `localhost:8080` and `8000` → `localhost:8000`, and tick "Enable port forwarding". With the usual four terminals running, open `http://localhost:8080` in Chrome on the phone: the phone treats `localhost` as secure, so "Install app" works as it will on the real site. Keep the computer's Chrome inspect tab open while testing.

**The native app (not the website):** `flutter run --dart-define-from-file=dart_defines.phone.json` with the phone connected by cable. Debug builds allow plain `http://` on the local network; release builds require `https://`. iOS builds need a Mac with Xcode.

### Researcher data

Researchers and admins get a **Research** tab in the app (website): choose sensors, days, averaging and columns, preview a chart and table, and download CSV, JSON or the script. The same data is in the API (`/api/v1/research/...`; try it at http://127.0.0.1:8000/docs after `/auth/login` and Authorize). Sensors are named by their PurpleAir index.

| Endpoint | What it gives |
|---|---|
| `GET /research/fields` | Every exportable column: unit, meaning, the PurpleAir field it comes from |
| `GET /research/sensors` | Every sensor we hold, with its first and last reading |
| `GET /research/coverage` | The periods we hold per sensor (a gap of more than 30 minutes splits them) |
| `GET /research/readings` | A preview (up to 2,000 rows) |
| `GET /research/export` | The whole selection as CSV (with BOM and a `#` header of units and method) or JSON, streamed; 20 per hour per account |
| `GET /research/script` | `download_air_quality.py`, a standard-library Python script with the selection filled in |
| `POST /research/download-link` | A link to the export (`kind=export`) or script (`kind=script`) for the same parameters, valid 2 minutes for this account; opened with `GET /research/download?ticket=` without a login header |

Common parameters: `sensors` (indexes, comma-separated) and/or `box_id`, `start` and `end` (dates or ISO times; without an offset they are read in `tz`, default `Asia/Jerusalem`), `bucket` (`raw`, `10m`, `30m`, `1h`, `6h`, `1d`, the same choices as PurpleAir) and `fields`. Averages leave out readings judged offline or unreliable; `n` is how many readings each row averages.

The script asks for the researcher's login, downloads everything our database holds, and fetches the rest straight from PurpleAir with the researcher's own key (`PURPLEAIR_API_KEY` or asked at run time; sent only to PurpleAir): sensors we don't poll, periods before, after or between what we hold, and PurpleAir columns we don't store (`extra_fields`). Each row's `source` column says where it came from.

### Administration

Admins manage the lab's setup in the app's **Admin** tab (shown to admins only), which uses `/api/v1/admin/...`:

| Endpoint | What it does |
|---|---|
| `GET /admin/users`, `POST /admin/users/invite`, `PATCH /admin/users/{id}` | List, invite, change role, deactivate (logs out everywhere) or restore. Nobody changes their own account, so an admin always remains |
| `GET/POST /admin/keys`, `POST /admin/keys/{id}/check`, `/activate`, `/deactivate`, `DELETE /admin/keys/{id}` | PurpleAir read keys: checked with PurpleAir, stored encrypted with `DATA_ENCRYPTION_KEYS`, one active at a time. The poller uses the active key from its next run; with none active it uses `PURPLEAIR_API_KEY` |
| `GET/POST /admin/areas`, `POST /admin/areas/estimate`, `PATCH`/`DELETE /admin/areas/{id}` | Polling areas: sensors PurpleAir has inside and an upper estimate of the points per month before saving; pause, resume, rename, resize, delete (readings stay) |
| `GET /admin/sensors`, `PATCH /admin/sensors/{index}` | Rename for the map or hide from the public |
| `GET /admin/settings`, `PUT /admin/settings/polling-interval`, `POST /admin/settings/retention` | Polling interval (60 to 3600 seconds); days of readings kept (30 to 3650). Lowering retention emails the admin a 6-digit code first |
| `GET /admin/status` | Poller heartbeat, recent polls and failures, database and Redis size, the key in use and PurpleAir's remaining points |
| `GET /admin/audit` | The activity log, filtered by action or person, newest first |

Every change is written to the activity log; keys and codes never are.

### Tests

```bash
cd backend && python -m pytest -q      # no Docker or .env needed
cd mobile && flutter test
```

The tests in `backend/tests/integration` (migrations, accounts, the SQL queries) need a real PostgreSQL and are skipped unless `TEST_DATABASE_URL` is set. They wipe that database, so use a separate one whose name contains `test`:

```bash
docker compose exec -T postgres psql -U air_user -d air_db -c "CREATE DATABASE air_test;"   # once
TEST_DATABASE_URL=postgresql+asyncpg://air_user:air_password@localhost:5433/air_test python -m pytest -q
```

(PowerShell: `$env:TEST_DATABASE_URL="postgresql+asyncpg://..."` and then `python -m pytest -q`.)

CI (`.github/workflows/ci.yml`) runs both on every push, the integration tests included (against its own throwaway Postgres), plus a production Docker image build and a Flutter web release build.

## Production deployment (web)

`docker-compose.prod.yml` runs everything on one server and one domain: Caddy (serves the web app, proxies `/api` to the backend, and gets HTTPS certificates automatically), the API, worker, beat, Postgres and Redis (password-protected). Only Caddy is exposed to the internet; the API applies database migrations on startup.

Requirements: a Linux server with Docker, a domain whose DNS points at it, ports 80 and 443 open.

```bash
cp .env.prod.example .env.prod        # fill in every value (SITE_ADDRESS = your domain); never commit it
deploy/build-web.sh --dart-define=API_BASE_URL=https://your-domain.com --dart-define=MAPTILER_KEY=<web map key>   # builds into mobile/build/web and compresses it
docker compose -f docker-compose.prod.yml --env-file .env.prod up -d --build
```

That's it — open `https://your-domain.com`. To deploy a new version: `git pull`, rebuild the web app, and run the same `up -d --build`.

In production the API **refuses to start** unless `DEBUG=false`, `SECRET_KEY` is a real 32+ character secret, and `CORS_ORIGINS` / `ALLOWED_HOSTS` list your real domain (no `*`).

Prefer separate hosting (e.g. the web app on a static host and a managed database)? `backend/Dockerfile` runs the API by default and the worker/beat with a different command — see the `worker`/`beat` services in the compose file. Add the web app's origin to `CORS_ORIGINS` in that case.

## Taking it to production (lab handover)

**Start with [GO_LIVE_GUIDE.md](GO_LIVE_GUIDE.md)**: the steps to production in order (lab account, GitHub organisation, domain, server, first admin, backups), each with who does it and how you know it is done, and where every secret is kept. What the supervisor buys, step by step: [SUPERVISOR_PURCHASES.md](SUPERVISOR_PURCHASES.md).

[LAB_PRODUCTION_GUIDE.md](LAB_PRODUCTION_GUIDE.md) is the detailed reference: it lists every account and membership the lab needs, who creates it, what it costs, how to set up the server and backups, how to ship and roll back releases, how to run it day to day, and how to publish the phone apps.

## Android / iOS

Not published yet. Everything needed — accounts, costs, signing, store listings — is in [MOBILE_PUBLISHING.md](MOBILE_PUBLISHING.md).

## Configuration reference

Backend settings come from `backend/.env` (development) or `.env.prod` (production):

| Variable | Purpose |
|---|---|
| `PURPLEAIR_API_KEY` | PurpleAir read key |
| `PURPLEAIR_BBOX_NWLAT/NWLNG/SELAT/SELNG` | Monitored area (defaults: Modiin) |
| `DATABASE_URL`, `REDIS_URL` | Connections (set automatically by the prod compose file) |
| `ENVIRONMENT`, `DEBUG`, `SECRET_KEY` | `production` enables the safety checks above |
| `CORS_ORIGINS`, `ALLOWED_HOSTS` | Allowed web origins / API hostnames |
| `SITE_ADDRESS` | Production domain served by Caddy |
| `DATA_RETENTION_DAYS` | How long readings are kept (default 365) |
| `MAPTILER_SERVER_KEY` | MapTiler key for place-search suggestions, used only by the server. Ideally a second key, separate from the web/app tile key; if your plan allows only one key, reuse the tile key (it can be limited to your domain: the server sends `PUBLIC_APP_URL` as its origin). Without it, search shows an error |
| `SEARCH_BBOX` | Area place search is limited to, `west,south,east,north` (default: Israel and surroundings) |

Flutter build-time settings (`--dart-define`): `API_BASE_URL`, `MAPTILER_KEY`, and the organization details printed on the privacy policy, terms and accessibility statement: `ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`. Until they are set those pages show marked placeholders. Build the web app with `--no-web-resources-cdn` so the rendering engine is served from your own server instead of Google's.

## Troubleshooting

- **Polling stopped / beat hangs**: beat uses RedBeat (schedule state in Redis). If you ever need a clean slate: `redis-cli DEL redbeat::lock redbeat::statics redbeat::schedule redbeat:poll_purpleair`.
- **Slow requests in local dev on Windows**: use `127.0.0.1`, not `localhost` (Windows tries IPv6 first; the dev server listens on IPv4, which costs ~200 ms per request). The app's default already does this.
- **Map tiles missing**: check the MapTiler key and its allowed origins in the MapTiler dashboard.
