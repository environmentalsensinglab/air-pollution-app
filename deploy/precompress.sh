#!/bin/sh
# Compress the built web app once, at the strongest settings, so Caddy serves
# the .br/.gz copies instead of compressing on every request. Brotli makes the
# first visit about 25 % smaller than gzip (measured: main.dart.js 1,079 KB
# gzip, 827 KB brotli; the CanvasKit engine 2,109 KB and 1,578 KB).
#
#   deploy/precompress.sh mobile/build/web
#
# Needs gzip; brotli too if installed (Ubuntu: sudo apt install brotli,
# macOS: brew install brotli). Run it after every "flutter build web".
set -eu
dir="${1:-mobile/build/web}"
[ -d "$dir" ] || { echo "No such folder: $dir" >&2; exit 1; }
if command -v brotli >/dev/null 2>&1; then have_brotli=1; else
  have_brotli=0; echo "brotli is not installed: making gzip copies only" >&2
fi
# Old copies first, so nothing stale is left behind.
find "$dir" -type f \( -name '*.br' -o -name '*.gz' \) -exec rm -f {} +
find "$dir" -type f \( -name '*.js' -o -name '*.mjs' -o -name '*.wasm' -o -name '*.json' -o -name '*.html' \
  -o -name '*.css' -o -name '*.ttf' -o -name '*.otf' -o -name '*.svg' -o -name 'NOTICES' \) | while read -r f; do
  gzip -9 -k -f "$f"
  [ "$have_brotli" = 1 ] && brotli -q 11 -f -k "$f"
done
echo "Compressed copies written in $dir"
