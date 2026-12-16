#!/bin/bash
# Nightly database copy, sent off the server to Backblaze B2.
#
#   deploy/backup.sh            # cron runs it every night (setup-server.sh)
#
# Keeps 30 nightly copies and, from the copy taken on the 1st of each month,
# 12 monthly ones. A copy counts only if PostgreSQL can read it back, so each
# one is checked before it is uploaded. The last 3 also stay on the server,
# for a quick restore without downloading.
#
# Settings: backup.env next to .env.prod (template: deploy/backup.env.example).
# If BACKUP_PING_URL is set, a monitor is told after every run (success, or
# /fail), so a night with no backup raises an alert too.
set -euo pipefail

main() {
  # shellcheck source=deploy/common.sh
  . "$(dirname "$0")/common.sh"
  local conf="${AIR_BACKUP_ENV:-$REPO/backup.env}"
  [ -f "$conf" ] || die "no $conf (copy deploy/backup.env.example and fill it in)"
  B2_KEY_ID="$(sed -n 's/^B2_KEY_ID=//p' "$conf" | tail -n 1)"
  B2_APP_KEY="$(sed -n 's/^B2_APP_KEY=//p' "$conf" | tail -n 1)"
  B2_BUCKET="$(sed -n 's/^B2_BUCKET=//p' "$conf" | tail -n 1)"
  PING="$(sed -n 's/^BACKUP_PING_URL=//p' "$conf" | tail -n 1)"
  if [ -z "$B2_KEY_ID" ] || [ -z "$B2_APP_KEY" ] || [ -z "$B2_BUCKET" ]; then
    die "B2_KEY_ID, B2_APP_KEY and B2_BUCKET must be set in $conf"
  fi

  # rclone reads the remote from the environment: no config file holds the key.
  export RCLONE_CONFIG_B2_TYPE=b2
  export RCLONE_CONFIG_B2_ACCOUNT="$B2_KEY_ID"
  export RCLONE_CONFIG_B2_KEY="$B2_APP_KEY"
  export RCLONE_CONFIG_B2_HARD_DELETE=true

  # Any failure (an error or die) tells the monitor; success is told below.
  trap 'on_exit $?' EXIT
  run
  ping_monitor ""
}

# shellcheck disable=SC2317,SC2329  # called by the EXIT trap
on_exit() {
  if [ "$1" -ne 0 ]; then ping_monitor /fail; fi
}

ping_monitor() {
  [ -n "${PING:-}" ] || return 0
  curl -fsS -m 10 --retry 3 "${PING%/}$1" >/dev/null || log "could not reach the backup monitor"
}

run() {
  local dir="$BACKUPS/nightly" day file
  mkdir -p "$dir"
  day="$(date -u +%Y-%m-%d)"
  file="$dir/air-$day.dump"

  log "copying the database"
  dc exec -T postgres sh -c 'pg_dump -Fc -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$file.part"
  chmod 600 "$file.part"
  dc exec -T postgres pg_restore --list < "$file.part" > /dev/null || die "the copy is unreadable"
  mv -f "$file.part" "$file"
  log "copy is readable: $(du -h "$file" | cut -f1)"

  log "uploading to b2:$B2_BUCKET"
  rclone copyto "$file" "b2:$B2_BUCKET/nightly/air-$day.dump" --retries 5
  if [ "$(date -u +%d)" = "01" ]; then
    rclone copyto "$file" "b2:$B2_BUCKET/monthly/air-$(date -u +%Y-%m).dump" --retries 5
    log "kept as this month's copy"
  fi

  # Keep 30 nightly and 12 monthly copies (by age, so a missed night or
  # month never deletes more than it should).
  rclone delete "b2:$B2_BUCKET/nightly" --min-age 31d
  rclone delete "b2:$B2_BUCKET/monthly" --min-age 366d
  # shellcheck disable=SC2012  # our own file names, no spaces
  ls -1t "$dir"/air-*.dump | tail -n +4 | xargs -r rm -f
  log "backup done: $(rclone lsf "b2:$B2_BUCKET/nightly" | wc -l) nightly, $(rclone lsf "b2:$B2_BUCKET/monthly" | wc -l) monthly copies"
}

main "$@"; exit $?
