# shellcheck shell=bash
# shellcheck disable=SC2034  # the variables are used by the scripts that source this
# Shared by the deploy kit's scripts (sourced, not run).
#
# Layout on the server (all under the repository folder, /opt/air):
#   .env.prod            the production settings (never in git)
#   backup.env           the backup storage key (never in git)
#   web/releases/<sha>/  each deployed web build; web/current points at one
#   web/incoming/        web builds uploaded by GitHub, waiting to be deployed
#   backups/             database copies: pre-deploy/ (last 5) and nightly/ (last 3)
#   .deploy/             what is deployed now and what came before

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WEB="$REPO/web"
STATE="$REPO/.deploy"
BACKUPS="$REPO/backups"
ENV_FILE="${AIR_ENV_FILE:-$REPO/.env.prod}"

log() { printf '%s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

dc() {
  docker compose -p air -f "$REPO/docker-compose.prod.yml" --env-file "$ENV_FILE" "$@"
}

# A value from .env.prod, read without running the file as a script.
env_value() {
  sed -n "s/^$1=//p" "$ENV_FILE" | tail -n 1 | sed -e 's/^"//' -e 's/"$//'
}

valid_sha() {
  grep -Eq '^[0-9a-f]{40}$' <<<"$1"
}

# The database's migration revision ("" when there is none yet).
db_revision() {
  dc exec -T postgres sh -c \
    'psql -tA -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT version_num FROM alembic_version" 2>/dev/null' \
    | tr -d '[:space:]' || true
}

# Base URL of the site on this machine, plus the curl option that sends the
# domain's name to 127.0.0.1 (so HTTPS is checked with the real certificate).
local_site() {
  site="$(env_value SITE_ADDRESS)"
  # AIR_LOCAL_URL: where this machine reaches the site, when that is not
  # 127.0.0.1 (running the deploy from inside a container, as a local test does).
  if [ -n "${AIR_LOCAL_URL:-}" ]; then SITE_URL="$AIR_LOCAL_URL"; SITE_RESOLVE=""; return; fi
  case "$site" in
    :*) SITE_URL="http://127.0.0.1$site"; SITE_RESOLVE="" ;;
    http://*) SITE_URL="$site"; SITE_RESOLVE="" ;;
    *) SITE_URL="https://$site"; SITE_RESOLVE="$site:443:127.0.0.1" ;;
  esac
}
