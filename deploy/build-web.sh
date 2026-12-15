#!/bin/sh
# Build the web app for production, from an empty folder, and compress it.
# Pass the --dart-define settings through, for example:
#
#   deploy/build-web.sh --dart-define=API_BASE_URL=https://<domain> --dart-define=MAPTILER_KEY=<web map key> ...
#
# Starting from an empty folder matters: Flutter leaves old files in place,
# and a stale main.dart.js.br from an earlier build would be served instead
# of the new main.dart.js.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf "$root/mobile/build/web"
(cd "$root/mobile" && flutter build web --release --no-web-resources-cdn "$@")
"$root/deploy/precompress.sh" "$root/mobile/build/web"
