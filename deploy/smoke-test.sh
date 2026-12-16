#!/bin/sh
# Checks that a running site works: the web app, the API, the database behind
# it and the security headers. Used by deploy.sh on the server, by CI against
# the full production setup, and by GitHub after a deploy, from outside.
#
#   deploy/smoke-test.sh https://air.example.org
#   deploy/smoke-test.sh https://air.example.org --resolve air.example.org:443:127.0.0.1
#   deploy/smoke-test.sh http://127.0.0.1 --wait-poller --timeout 200
#
# --resolve    passed to curl: reach the domain at another address (the server
#              checking itself, with its real certificate)
# --wait-poller also wait until the background poller has run (it beats every
#              minute); not about new data, which needs a working PurpleAir key
# --timeout    seconds to keep retrying, for all the checks together (default
#              120): a site that is still starting is not yet a failure
set -eu

[ $# -ge 1 ] || { echo "usage: $0 <base url> [--resolve h:p:a] [--wait-poller] [--timeout s]" >&2; exit 2; }
BASE="${1%/}"; shift
RESOLVE=""; WAIT_POLLER=0; TIMEOUT=120
while [ $# -gt 0 ]; do
  case "$1" in
    --resolve) RESOLVE="$2"; shift 2 ;;
    --wait-poller) WAIT_POLLER=1; shift ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAILED=0
# One deadline for all the checks: a site that is still starting gets the
# whole time once, and one that never answers fails after it, not 9 times it.
DEADLINE=$(( $(date +%s) + TIMEOUT ))

fetch() { # path -> writes $TMP/body and $TMP/headers, prints the status code (000: no answer)
  if [ -n "$RESOLVE" ]; then
    curl -sS -o "$TMP/body" -D "$TMP/headers" -w '%{http_code}' --max-time 20 \
      --resolve "$RESOLVE" "$BASE$1" 2>"$TMP/err" || true
  else
    curl -sS -o "$TMP/body" -D "$TMP/headers" -w '%{http_code}' --max-time 20 \
      "$BASE$1" 2>"$TMP/err" || true
  fi
}

# check <name> <path> <expected status> [text the body must contain] [header that must be present]
check() {
  name="$1"; path="$2"; want="$3"; text="${4:-}"; header="${5:-}"
  while :; do
    code="$(fetch "$path")"
    ok=1
    [ "$code" = "$want" ] || ok=0
    if [ "$ok" = 1 ] && [ -n "$text" ] && ! grep -q -- "$text" "$TMP/body"; then ok=0; fi
    if [ "$ok" = 1 ] && [ -n "$header" ] && ! grep -qi "^$header" "$TMP/headers"; then ok=0; fi
    if [ "$ok" = 1 ]; then echo "ok    $name"; return 0; fi
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      echo "FAIL  $name: $path answered $code$( [ -s "$TMP/err" ] && printf ' (%s)' "$(head -c 200 "$TMP/err")")"
      FAILED=1; return 0
    fi
    sleep 3
  done
}

check "API is up"                 /health                       200 '"ok"'
check "web app page"              /                             200 '<title' 'x-content-type-options: nosniff'
check "web app code"              /main.dart.js                 200
check "web app starts"            /flutter_bootstrap.js         200
check "an unknown page opens the app" /some/deep/link          200 '<title'
check "sensors from the database" /api/v1/sensors/with-readings 200 '\['
check "areas from the database"   /api/v1/boxes/                200 '\['
check "location allowed for the page only" / 200 '' 'permissions-policy: .*geolocation=(self)'
if [ "$WAIT_POLLER" = 1 ]; then
  # 200 or 503: only the "poller" part matters here (new data needs a key).
  while :; do
    fetch /api/v1/health/data >/dev/null
    if grep -q '"poller":true' "$TMP/body"; then echo "ok    background poller runs"; break; fi
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      echo "FAIL  background poller: $(head -c 300 "$TMP/body")"; FAILED=1; break
    fi
    sleep 5
  done
fi

if [ "$FAILED" = 1 ]; then echo "Smoke test FAILED for $BASE"; exit 1; fi
echo "Smoke test passed for $BASE"
