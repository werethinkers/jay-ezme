#!/bin/bash
# release.sh — build and sign locally, then publish to GitHub and update the feed.
#
# Prerequisites (one-time per machine — see docs/RELEASING.md):
#   1. Xcode Command Line Tools installed
#   2. Developer ID Application cert imported into your keychain
#   3. xcrun notarytool store-credentials "KeyDoNotarization" ...
#   4. brew install gh && gh auth login
#
# Usage:
#   ./release.sh
#
# Configurable env vars (override defaults without editing this file):
#   SIGN_IDENTITY        — codesign identity (default: team Developer ID cert)
#   NOTARIZATION_PROFILE — keychain profile for notarytool (default: KeyDoNotarization)
#   EZME_RELEASE_TOKEN   — if set, records the release in the Supabase database
set -euo pipefail
cd "$(dirname "$0")"

REPO="werethinkers/jay-ezme"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application: abhijay jain (PY9D2VJ6VQ)}"
NOTARIZATION_PROFILE="${NOTARIZATION_PROFILE:-KeyDoNotarization}"
SUPABASE_URL="https://cmwnjexfpcfpoeyemxhb.supabase.co"
SUPABASE_KEY="sb_publishable_0d1Osr0mqhLIlJHUW-nJqQ_g65tRdbr"

# --- preflight checks ---
if ! command -v gh &>/dev/null; then
  echo "ERROR: gh CLI not found. Run: brew install gh && gh auth login"
  exit 1
fi

# --- pull latest to avoid build-number collisions when multiple devs release ---
echo "==> Syncing with origin..."
git stash --include-untracked 2>/dev/null || true
git pull --rebase origin main
git stash pop 2>/dev/null || true

# --- version + build number (auto-increment from last published release) ---
VERSION="$(tr -d '[:space:]' < app/VERSION)"
LAST_BUILD="$(python3 -c "import json; print(json.load(open('update/latest.json'))['build'])")"
BUILD=$((LAST_BUILD + 1))
TAG="v${VERSION}-build${BUILD}"

echo "==> KeyDo $VERSION build $BUILD ($TAG)"
echo ""

# --- build + sign locally ---
OUT="$(mktemp -d)"
BUILD_NUMBER="$BUILD" OUT_DIR="$OUT" SIGN_IDENTITY="$SIGN_IDENTITY" \
  NOTARIZATION_PROFILE="$NOTARIZATION_PROFILE" ./app/build.sh

ZIP="$OUT/EzMe-${VERSION}-macOS.zip"
[ -f "$ZIP" ] || { echo "ERROR: zip not found at $ZIP"; exit 1; }
cp "$ZIP" "$OUT/EzMe-macOS.zip"

echo ""
echo "==> Build complete, publishing release..."

# --- sha256 for the update feed ---
SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
RELEASE_URL="https://github.com/${REPO}/releases/download/${TAG}/EzMe-${VERSION}-macOS.zip"

# --- publish GitHub release ---
gh release create "$TAG" \
  "$ZIP" \
  "$OUT/EzMe-macOS.zip" \
  --repo "$REPO" \
  --title "KeyDo $VERSION (build $BUILD)" \
  --notes-file app/RELEASE_NOTES.md \
  --latest

echo "==> GitHub release created: https://github.com/${REPO}/releases/tag/${TAG}"

# --- update update/latest.json ---
python3 -c "
import json, datetime
notes = open('app/RELEASE_NOTES.md', encoding='utf-8').read().strip()
feed = {
    'version': '$VERSION',
    'build': $BUILD,
    'url': '$RELEASE_URL',
    'sha256': '$SHA',
    'notes': notes,
    'published': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
    'minimumSystemVersion': '14.0',
}
open('update/latest.json', 'w', encoding='utf-8').write(json.dumps(feed, indent=2) + '\n')
"

echo "==> Updated update/latest.json"

# --- commit + push latest.json ---
git add update/latest.json
git commit -m "Publish KeyDo $VERSION build $BUILD"
git stash --include-untracked 2>/dev/null || true
for i in 1 2 3; do git pull --rebase origin main && git push origin HEAD:main && break; sleep 5; done
git stash pop 2>/dev/null || true

echo "==> Pushed update/latest.json"

# --- record in Supabase (optional) ---
if [ -n "${EZME_RELEASE_TOKEN:-}" ]; then
  PAYLOAD_FILE="$(mktemp)"
  python3 -c "
import json, os
print(json.dumps({
    'p_token': os.environ['EZME_RELEASE_TOKEN'],
    'p_version': '$VERSION',
    'p_build': $BUILD,
    'p_url': '$RELEASE_URL',
    'p_sha256': '$SHA',
    'p_notes': open('app/RELEASE_NOTES.md', encoding='utf-8').read().strip(),
    'p_minimum_system_version': '14.0',
}))
" > "$PAYLOAD_FILE"
  curl -fsS -X POST "$SUPABASE_URL/rest/v1/rpc/publish_release" \
    -H "apikey: $SUPABASE_KEY" \
    -H "Authorization: Bearer $SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    --data @"$PAYLOAD_FILE"
  rm -f "$PAYLOAD_FILE"
  echo "==> Recorded in Supabase"
else
  echo "==> Skipped Supabase record (set EZME_RELEASE_TOKEN env var to enable)"
fi

rm -rf "$OUT"

echo ""
echo "Done. KeyDo $VERSION build $BUILD is live."
echo "  Release:  https://github.com/${REPO}/releases/tag/${TAG}"
echo "  Feed:     https://ezme.ezyourlife.com/update/latest.json"
