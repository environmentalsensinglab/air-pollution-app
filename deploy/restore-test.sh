#!/bin/bash
# Proves a backup can be restored: loads it into a throwaway PostgreSQL (its
# own container, deleted afterwards; the live database is never touched) and
# checks that the data is there.
#
#   deploy/restore-test.sh                       # the newest copy in Backblaze
#   deploy/restore-test.sh backups/nightly/air-2026-12-16.dump   # a local file
#   ... --allow-empty   # a new database with no readings yet passes too (CI)
#
# Run it after setting up backups, then every three months (cron does it on
# the 1st of January, April, July and October; see setup-server.sh).
set -euo pipefail

main() {
  # shellcheck source=deploy/common.sh
  . "$(dirname "$0")/common.sh"
  local file="" allow_empty=0
  # Not local: the EXIT trap runs after main has returned.
  TMP_DIR="" CONTAINER=""
  for a in "$@"; do
    case "$a" in
      --allow-empty) allow_empty=1 ;;
      *) file="$a" ;;
    esac
  done
  TMP_DIR="$(mktemp -d)"
  CONTAINER="air-restore-test-$$"
  trap 'docker rm -f "$CONTAINER" >/dev/null 2>&1 || true; rm -rf "$TMP_DIR"' EXIT

  if [ -z "$file" ]; then
    local conf="${AIR_BACKUP_ENV:-$REPO/backup.env}"
    [ -f "$conf" ] || die "no $conf, and no file given"
    export RCLONE_CONFIG_B2_TYPE=b2
    RCLONE_CONFIG_B2_ACCOUNT="$(sed -n 's/^B2_KEY_ID=//p' "$conf" | tail -n 1)"
    RCLONE_CONFIG_B2_KEY="$(sed -n 's/^B2_APP_KEY=//p' "$conf" | tail -n 1)"
    export RCLONE_CONFIG_B2_ACCOUNT RCLONE_CONFIG_B2_KEY
    local bucket newest
    bucket="$(sed -n 's/^B2_BUCKET=//p' "$conf" | tail -n 1)"
    newest="$(rclone lsf "b2:$bucket/nightly" | sort | tail -n 1)"
    [ -n "$newest" ] || die "no nightly copy in b2:$bucket"
    log "downloading $newest"
    rclone copyto "b2:$bucket/nightly/$newest" "$TMP_DIR/restore.dump"
    file="$TMP_DIR/restore.dump"
  fi
  [ -f "$file" ] || die "no such file: $file"

  log "starting a throwaway database"
  docker run -d --name "$CONTAINER" -e POSTGRES_PASSWORD="$(head -c 18 /dev/urandom | base64)" \
    -e POSTGRES_DB=restore_test postgres:15 >/dev/null
  for _ in $(seq 60); do
    docker exec "$CONTAINER" pg_isready -U postgres -d restore_test >/dev/null 2>&1 && break
    sleep 1
  done
  sleep 2  # the image restarts the server once after its first start

  log "restoring $(du -h "$file" | cut -f1)"
  docker exec -i "$CONTAINER" pg_restore --no-owner -U postgres -d restore_test < "$file"

  q() { docker exec "$CONTAINER" psql -tA -U postgres -d restore_test -c "$1"; }
  local readings sensors users revision newest_reading
  revision="$(q 'SELECT version_num FROM alembic_version')"
  readings="$(q 'SELECT count(*) FROM readings')"
  sensors="$(q 'SELECT count(*) FROM sensors')"
  users="$(q 'SELECT count(*) FROM users')"
  newest_reading="$(q "SELECT coalesce(max(timestamp)::text, 'none') FROM readings")"
  echo "  migration revision: $revision"
  echo "  readings:           $readings (newest: $newest_reading)"
  echo "  sensors:            $sensors"
  echo "  accounts:           $users"
  [ -n "$revision" ] || die "restored copy has no migration revision"
  [ "$readings" -gt 0 ] || [ "$allow_empty" = 1 ] || die "restored copy has no readings"
  log "restore test passed"
}

main "$@"; exit $?
