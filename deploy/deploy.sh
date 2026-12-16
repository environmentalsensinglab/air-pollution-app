#!/bin/bash
# Deploys one version of the app on the server, and puts the previous one back
# by itself if the new one does not pass its checks.
#
#   deploy/deploy.sh deploy <commit sha>   # normally run by GitHub (see ssh-gate.sh)
#   deploy/deploy.sh rollback              # back to the version before the last deploy
#   deploy/deploy.sh status
#
# A deploy:
#   1. takes a copy of the database (backups/pre-deploy/, the last 5 are kept);
#   2. moves the code to the commit, which must be on main;
#   3. rebuilds and restarts the containers (the API applies any migration);
#   4. switches the web app to the build GitHub uploaded for that commit;
#   5. checks the site from this machine: API, database, web app, headers, and
#      that the background poller runs.
# If a check fails, the previous commit and web build come back, and if a
# migration ran, the database copy from step 1 is restored first.
#
# Only one deploy runs at a time. Options (for CI's test of this script):
#   --local   use the commit as it is in this checkout: no fetch, no main check
set -euo pipefail

main() {
  # shellcheck source=deploy/common.sh
  . "$(dirname "$0")/common.sh"
  local cmd="${1:-}"; shift || true
  LOCAL=0
  local args=()
  for a in "$@"; do
    case "$a" in
      --local) LOCAL=1 ;;
      *) args+=("$a") ;;
    esac
  done
  mkdir -p "$STATE" "$WEB/releases" "$WEB/incoming" "$BACKUPS/pre-deploy"
  [ -f "$ENV_FILE" ] || die "no settings file at $ENV_FILE"

  exec 9>"$STATE/lock"
  flock -w 900 9 || die "another deploy is still running"

  case "$cmd" in
    deploy) [ "${#args[@]}" -eq 1 ] || die "usage: deploy.sh deploy <sha>"; deploy "${args[0]}" ;;
    rollback) rollback "requested" ;;
    status) status ;;
    *) die "usage: deploy.sh deploy <sha> | rollback | status" ;;
  esac
}

status() {
  echo "deployed: $(cat "$STATE/current" 2>/dev/null || echo none)"
  echo "previous: $(cat "$STATE/previous" 2>/dev/null || echo none)"
  echo "web:      $(readlink "$WEB/current" 2>/dev/null || echo none)"
  dc ps --format '{{.Service}}: {{.Status}}' || true
}

# The web build for <sha>, unpacked into web/releases/<sha>.
unpack_web() {
  local sha="$1" tarball="$WEB/incoming/$1.tar.gz"
  if [ -f "$WEB/releases/$sha/index.html" ]; then return 0; fi
  [ -f "$tarball" ] || die "no web build uploaded for $sha (expected $tarball)"
  rm -rf "$WEB/releases/$sha.tmp"
  mkdir -p "$WEB/releases/$sha.tmp"
  tar -xzf "$tarball" --no-same-owner -C "$WEB/releases/$sha.tmp"
  [ -f "$WEB/releases/$sha.tmp/index.html" ] || die "the web build for $sha has no index.html"
  # Readable by Caddy, which runs as another user inside its container.
  chmod -R a+rX "$WEB/releases/$sha.tmp"
  mv "$WEB/releases/$sha.tmp" "$WEB/releases/$sha"
}

# Points web/current at a release in one step (visitors never see a half state).
switch_web() {
  ln -sfn "releases/$1" "$WEB/current.new"
  mv -Tf "$WEB/current.new" "$WEB/current"
  log "web app now serves $1"
}

checkout() {
  local sha="$1"
  if [ "$LOCAL" = 0 ]; then
    git -C "$REPO" fetch --quiet origin main
    git -C "$REPO" merge-base --is-ancestor "$sha" origin/main \
      || die "$sha is not on main: refusing to deploy it"
  fi
  git -C "$REPO" -c advice.detachedHead=false checkout --quiet --detach "$sha"
}

start_stack() {
  # "|| return": inside an "if", bash ignores set -e, so say it explicitly.
  dc up -d --build --remove-orphans || return 1
  # Caddy reads its settings at start: pick up a changed Caddyfile too.
  dc exec -T web caddy reload --config /etc/caddy/Caddyfile >/dev/null 2>&1 || true
}

healthy() {
  local timeout="${DEPLOY_HEALTH_TIMEOUT:-300}" deadline
  deadline=$(( $(date +%s) + timeout ))
  log "waiting for the API to report healthy (migrations run first)"
  while :; do
    local id state
    id="$(dc ps -q api)"
    state="$( [ -n "$id" ] && docker inspect --format '{{.State.Health.Status}}' "$id" 2>/dev/null || echo missing)"
    [ "$state" = healthy ] && break
    if [ "$(date +%s)" -ge "$deadline" ]; then
      log "API is $state after ${timeout}s"; dc logs --tail 40 api || true; return 1
    fi
    sleep 5
  done
  for svc in worker beat web; do
    [ -n "$(dc ps -q --status running "$svc")" ] || { log "$svc is not running"; dc logs --tail 40 "$svc" || true; return 1; }
  done
  local_site
  local resolve=()
  [ -n "$SITE_RESOLVE" ] && resolve=(--resolve "$SITE_RESOLVE")
  "$REPO/deploy/smoke-test.sh" "$SITE_URL" "${resolve[@]}" --wait-poller --timeout 180
}

backup_before() {
  local label="$1" file
  file="$BACKUPS/pre-deploy/$(date -u +%Y%m%dT%H%M%SZ)-$label.dump"
  if [ -z "$(dc ps -q --status running postgres)" ]; then
    log "database not running yet (first deploy?): no copy to take"
    : > "$STATE/pending-dump"
    return 0
  fi
  log "copying the database to $file"
  dc exec -T postgres sh -c 'pg_dump -Fc -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$file.part"
  dc exec -T postgres pg_restore --list < "$file.part" > /dev/null || die "the database copy is unreadable"
  chmod 600 "$file.part"
  mv "$file.part" "$file"
  printf '%s\n' "$file" > "$STATE/pending-dump"
  # Keep the last 5.
  # shellcheck disable=SC2012  # our own file names, no spaces
  ls -1t "$BACKUPS/pre-deploy/"*.dump 2>/dev/null | tail -n +6 | xargs -r rm -f
}

restore_dump() {
  local file="$1"
  log "restoring the database from $file"
  dc stop api worker beat
  dc exec -T postgres sh -c 'psql -q -U "$POSTGRES_USER" -d postgres -c "DROP DATABASE IF EXISTS \"$POSTGRES_DB\" WITH (FORCE)" && createdb -U "$POSTGRES_USER" "$POSTGRES_DB"'
  dc exec -T postgres sh -c 'pg_restore --no-owner -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < "$file"
}

deploy() {
  local sha="$1" prev rev_before rev_after
  valid_sha "$sha" || die "not a commit sha: $sha"
  prev="$(cat "$STATE/current" 2>/dev/null || true)"
  if [ "$prev" = "$sha" ]; then log "$sha is already deployed: checking it"; fi
  log "deploying $sha (previous: ${prev:-none})"

  unpack_web "$sha"
  rev_before="$(db_revision)"
  backup_before "${prev:0:12}"
  printf '%s\n' "$rev_before" > "$STATE/pending-revision"

  checkout "$sha"
  if start_stack && switch_web "$sha" && healthy; then
    rev_after="$(db_revision)"
    [ "$prev" != "$sha" ] && [ -n "$prev" ] && printf '%s\n' "$prev" > "$STATE/previous"
    printf '%s\n' "$sha" > "$STATE/current"
    mv -f "$STATE/pending-dump" "$STATE/previous-dump"
    mv -f "$STATE/pending-revision" "$STATE/previous-revision"
    [ "$rev_before" != "$rev_after" ] && log "database migrated: ${rev_before:-empty} -> $rev_after"
    cleanup
    log "deployed $sha"
    return 0
  fi

  log "the new version failed its checks"
  if [ -z "$prev" ]; then
    die "this was the first deploy, so there is nothing to go back to; see the log above"
  fi
  # Roll back to what was running, with this deploy's own database copy.
  printf '%s\n' "$prev" > "$STATE/previous"
  printf '%s\n' "$sha" > "$STATE/current"
  mv -f "$STATE/pending-dump" "$STATE/previous-dump"
  mv -f "$STATE/pending-revision" "$STATE/previous-revision"
  rollback "failed checks"
  die "deploy of $sha failed; $prev is back"
}

# Back to the previous version. Restores the pre-deploy database copy only if
# the database's migration changed since then (otherwise readings collected
# after the deploy are kept).
rollback() {
  local why="$1" prev dump rev_then rev_now
  prev="$(cat "$STATE/previous" 2>/dev/null || true)"
  [ -n "$prev" ] || die "no previous version recorded: nothing to roll back to"
  dump="$(cat "$STATE/previous-dump" 2>/dev/null || true)"
  rev_then="$(cat "$STATE/previous-revision" 2>/dev/null || true)"
  rev_now="$(db_revision)"
  log "rolling back to $prev ($why)"

  [ -d "$WEB/releases/$prev" ] || die "the web build of $prev is gone; deploy it again instead"
  if [ "$rev_now" != "$rev_then" ]; then
    if [ -z "$dump" ] || [ ! -f "$dump" ]; then
      die "the database changed (${rev_then:-empty} -> $rev_now) and its copy is missing; restore by hand"
    fi
    restore_dump "$dump"
  fi
  git -C "$REPO" -c advice.detachedHead=false checkout --quiet --detach "$prev"
  start_stack
  switch_web "$prev"
  healthy || die "the previous version $prev also fails its checks: look at the server now"
  printf '%s\n' "$prev" > "$STATE/current"
  rm -f "$STATE/previous"
  log "rolled back to $prev"
}

cleanup() {
  # Keep the web builds of the last 5 deploys, and nothing waiting.
  local keep
  keep="$( (cat "$STATE/current" "$STATE/previous" 2>/dev/null; ls -1t "$WEB/releases") | awk '!seen[$0]++' | head -n 5)"
  for d in "$WEB/releases"/*; do
    [ -e "$d" ] || continue
    grep -qx "$(basename "$d")" <<<"$keep" || rm -rf "$d"
  done
  find "$WEB/incoming" -type f -mtime +1 -delete 2>/dev/null || true
  rm -f "$WEB/incoming/$(cat "$STATE/current").tar.gz"
  docker image prune -f >/dev/null 2>&1 || true
}

main "$@"; exit $?
