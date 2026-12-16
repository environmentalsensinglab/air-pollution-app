#!/bin/bash
# The only thing GitHub's deploy key can do on the server. setup-server.sh puts
# the key in ~/.ssh/authorized_keys with command="…/ssh-gate.sh", so whatever
# the connection asks for arrives here in SSH_ORIGINAL_COMMAND, and only these
# requests are accepted:
#
#   upload <sha>    the web build for that commit, as a .tar.gz on stdin
#   deploy <sha>    deploy that commit (it must be on main)
#   rollback        back to the version before the last deploy
#   status          what is deployed
#
# No shell, no other command, no file outside web/incoming.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
MAX_UPLOAD_BYTES=$((200 * 1024 * 1024))

# Split the request into words, with no * or ? expansion.
set -f
# shellcheck disable=SC2086
set -- ${SSH_ORIGINAL_COMMAND:-}
action="${1:-}"; sha="${2:-}"

need_sha() {
  if ! grep -Eq '^[0-9a-f]{40}$' <<<"$sha"; then
    echo "refused: expected a 40-character commit sha" >&2; exit 1
  fi
}

case "$action" in
  upload)
    [ $# -eq 2 ] || { echo "refused" >&2; exit 1; }
    need_sha
    mkdir -p "$REPO/web/incoming"
    part="$REPO/web/incoming/$sha.tar.gz.part"
    head -c "$MAX_UPLOAD_BYTES" > "$part"
    gzip -t "$part" || { rm -f "$part"; echo "refused: not a complete .tar.gz" >&2; exit 1; }
    mv -f "$part" "$REPO/web/incoming/$sha.tar.gz"
    echo "received web build for $sha"
    ;;
  deploy)
    [ $# -eq 2 ] || { echo "refused" >&2; exit 1; }
    need_sha
    exec "$REPO/deploy/deploy.sh" deploy "$sha"
    ;;
  rollback)
    [ $# -eq 1 ] || { echo "refused" >&2; exit 1; }
    exec "$REPO/deploy/deploy.sh" rollback
    ;;
  status)
    [ $# -eq 1 ] || { echo "refused" >&2; exit 1; }
    exec "$REPO/deploy/deploy.sh" status
    ;;
  *)
    echo "refused: this key can only upload, deploy, rollback or status" >&2
    exit 1
    ;;
esac
