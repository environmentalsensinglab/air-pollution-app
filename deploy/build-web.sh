#!/bin/sh
# Build the web app for production, from an empty folder, compress it, and
# make it the one served (web/current). GitHub's deploys don't use this: they
# build in GitHub Actions and upload the result (.github/workflows/deploy.yml).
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

# Serve it: copy into web/releases/ and point web/current at it, as
# deploy.sh does with GitHub's builds. (Caddy serves web/current.)
release="manual-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$root/web/releases"
cp -R "$root/mobile/build/web" "$root/web/releases/$release"
chmod -R a+rX "$root/web/releases/$release"
ln -sfn "releases/$release" "$root/web/current"
echo "Now serving web/releases/$release"
