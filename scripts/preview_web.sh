#!/usr/bin/env bash
# Build the Flutter web bundle for a LOCAL preview and serve it at the site root.
#
# GitHub Pages publishes from /GasDirect/, so .github/workflows/deploy-pages.yml
# builds that bundle with --base-href "/GasDirect/". Such a bundle is only valid
# under /GasDirect/: serve it from a root-path server and the browser asks for
# /GasDirect/flutter_bootstrap.js, gets a 404, and paints a blank page with no
# console error.
#
# This script always builds with base "/" and serves build/web at
# http://127.0.0.1:PREVIEW_PORT, so the two can never be mismatched. It never
# touches the Pages workflow: CI keeps building with /GasDirect/.
#
#   ./scripts/preview_web.sh                       # build + serve on port 8099
#   PREVIEW_PORT=8181 ./scripts/preview_web.sh     # another port
#   ./scripts/preview_web.sh --build-only          # just rebuild build/web
#
# SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, ENABLE_MOBILE_MONEY and FLUTTER can be
# overridden through the environment; the defaults match the Pages workflow.

set -euo pipefail

cd "$(dirname "$0")/.."

case "${1:-}" in
  '' | --build-only) ;;
  *)
    echo "usage: $0 [--build-only]" >&2
    exit 2
    ;;
esac
BUILD_ONLY="${1:-}"

# Deliberately not PORT: hosts and dev servers export PORT (this Desktop sets
# PORT=0), which would otherwise move the preview or break the port check.
PREVIEW_PORT="${PREVIEW_PORT:-8099}"
FLUTTER="${FLUTTER:-flutter}"
SUPABASE_URL_VALUE="${SUPABASE_URL:-https://yqbamwkshtofusdnsowy.supabase.co}"
# The publishable (anon) key is public by design: it only grants what the
# Supabase row-level policies allow.
SUPABASE_KEY_VALUE="${SUPABASE_PUBLISHABLE_KEY:-sb_publishable_75b1xkcPuycuAN5cqIzHMA__OdE2gIq}"
MOBILE_MONEY_VALUE="${ENABLE_MOBILE_MONEY:-false}"

# A preview left over from an earlier session would serve a stale bundle and look
# like a broken rebuild, so check before spending a build on it. /dev/tcp is a
# bash builtin; where bash lacks it the redirect just fails and we carry on.
if [ "$BUILD_ONLY" != "--build-only" ] && ( : </dev/tcp/127.0.0.1/"$PREVIEW_PORT" ) 2>/dev/null; then
  echo "!! something is already listening on 127.0.0.1:$PREVIEW_PORT (an older preview?)." >&2
  echo "   Stop it first, or use another port: PREVIEW_PORT=8181 $0" >&2
  exit 1
fi

# Git Bash rewrites a bare "/" argument -- and the value after "=" in
# --base-href=/ -- into a Windows path, which Flutter then rejects. Exclude just
# this flag; bash on Linux ignores MSYS2_ARG_CONV_EXCL and needs no exclusion.
echo '==> flutter build web --release --base-href "/"   (local preview)'
MSYS2_ARG_CONV_EXCL='--base-href' "$FLUTTER" build web --release \
  --base-href=/ \
  --dart-define="SUPABASE_URL=$SUPABASE_URL_VALUE" \
  --dart-define="SUPABASE_PUBLISHABLE_KEY=$SUPABASE_KEY_VALUE" \
  --dart-define="ENABLE_MOBILE_MONEY=$MOBILE_MONEY_VALUE"

# Serving a bundle built for another base is exactly the blank-screen bug, so
# read the base the built index.html actually declares and refuse anything
# other than "/".
INDEX=build/web/index.html
if [ ! -f "$INDEX" ]; then
  echo "!! $INDEX is missing after the build." >&2
  exit 1
fi
BASE_HREF=$(sed -n '/<base [^>]*href="/{s/.*<base [^>]*href="\([^"]*\)".*/\1/;p;q;}' "$INDEX")
if [ "$BASE_HREF" != "/" ]; then
  echo "!! $INDEX declares <base href=\"${BASE_HREF:-<none>}\">, expected \"/\"." >&2
  echo '   This bundle was built for another base path; serving it at the site' >&2
  echo '   root would 404 flutter_bootstrap.js and paint a blank page.' >&2
  exit 1
fi

if [ "$BUILD_ONLY" = "--build-only" ]; then
  echo '==> built build/web with base "/" (not serving; --build-only)'
  exit 0
fi

echo "==> serving build/web at http://127.0.0.1:$PREVIEW_PORT/   (Ctrl+C stops it)"
echo '    GitHub Pages still builds with /GasDirect/ (.github/workflows/deploy-pages.yml)'

cd build/web
# Probe that a python can actually run http.server: `command -v python` also
# matches the Windows Store stub, and a bare python may be Python 2.
if python3 -c 'import http.server' >/dev/null 2>&1; then
  exec python3 -m http.server "$PREVIEW_PORT" --bind 127.0.0.1
fi
if python -c 'import http.server' >/dev/null 2>&1; then
  exec python -m http.server "$PREVIEW_PORT" --bind 127.0.0.1
fi
if command -v npx >/dev/null 2>&1; then
  # -c-1 disables caching so a rebuild is picked up on refresh.
  exec npx --yes http-server . -p "$PREVIEW_PORT" -a 127.0.0.1 -c-1
fi
echo '!! No Python 3 and no Node found to serve build/web.' >&2
echo '   Install python3 or node, or serve build/web at the site root another way.' >&2
exit 1
