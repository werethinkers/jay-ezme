#!/bin/bash
# Draws every KeyDo page in the light and the dark look and saves the pictures.
#   mac-page-shots.sh <KeyDoDev.app> <folder for the pictures>
# A copy of the app runs under another name (its own settings) with an empty home folder of its own, so no saved shortcut,
# setting or key is read or changed, and with its window outside the screen. It quits by itself; after eighteen minutes it is stopped.
set -uo pipefail
APP="$1"; OUT="$2"
TEST_ID="com.ezme.mac.arinjay.pagetest"
COPY_DIR="$(mktemp -d)"; COPY="$COPY_DIR/KeyDoPageTest.app"
ditto "$APP" "$COPY" || exit 1
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $TEST_ID" "$COPY/Contents/Info.plist" || exit 1
codesign --force --sign - "$COPY" >/dev/null 2>&1 || exit 1
BIN="$COPY/Contents/MacOS/EzMe"
rm -rf "$OUT" 2>/dev/null; mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
for look in light dark; do
  HOME_DIR="$(mktemp -d)"; mkdir -p "$HOME_DIR/Library/Preferences" "$HOME_DIR/Library/Application Support" "$HOME_DIR/Documents" "$HOME_DIR/Desktop" "$HOME_DIR/Downloads"
  defaults delete "$TEST_ID" >/dev/null 2>&1
  dark=NO; [ "$look" = dark ] && dark=YES
  EZME_ONLY="$(head -1 ../shots-wanted.txt 2>/dev/null)" EZME_SHOTS="$OUT/$look" CFFIXED_USER_HOME="$HOME_DIR" "$BIN" -keydoDarkLook "$dark" -keydoWelcomeDone YES -keydoWithoutAccount YES -keydoWhatsNewSkip YES -keydoKeychainUsed NO -ezmeTourSeen YES -ApplePersistenceIgnoreState YES >"$OUT/$look.txt" 2>&1 &
  pid=$!
  # What the main thread is busy with, when the flag file says so.
  if grep -q sample ../shots-wanted.txt 2>/dev/null; then (sleep 2; sample "$pid" 110 4 -file "$OUT/$look-sample.txt" >/dev/null 2>&1) & fi
  for _ in $(seq 1 1080); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null; echo "$look finished with $? and $(ls "$OUT/$look" 2>/dev/null | grep -c png) pictures" | tee -a "$OUT/result.txt"
  rm -rf "$HOME_DIR"
done
defaults delete "$TEST_ID" >/dev/null 2>&1
rm -rf "$COPY_DIR"
