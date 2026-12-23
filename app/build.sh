#!/bin/bash
# Builds KeyDo (the app bundle file is still named EzMe.app so installed copies update in place) and a distributable zip. Runs on macOS with Xcode command line tools.
#   BUILD_NUMBER   CFBundleVersion (default: 169)
#   OUT_DIR        output folder (default: app/build)
#   SWIFT_OPT      optimiser flag (default -O; pull request builds pass -Onone, which compiles much faster)
#   SIGN_IDENTITY  codesign identity (name or SHA-1). Empty = ad-hoc signature.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="${BUILD_NUMBER:-169}"
OUT="${OUT_DIR:-build}"
APP="$OUT/EzMe.app"
SRC="Sources/EzMe"
# ISLAND_DEMO=1 makes "KeyDo Island", a separate app for trying the Dynamic Island: own name, own folder, own keychain entry, no updates.
# The sources are changed in a temporary copy only, so the real app is built exactly as written.
if [ -n "${ISLAND_DEMO:-}" ]; then
  APP="$OUT/KeyDo Island.app"
  SRC="$(mktemp -d)/EzMe"; cp -R Sources/EzMe "$SRC"
  perl -pi -e 's/(?:FileManager\.default|\bfm)\.urls\(for: ?\.applicationSupportDirectory, ?in: ?\.userDomainMask\)/KeyDoIslandFolders.support/g; s/"com\.minij\.mac"/"com.minij.mac.island"/g' "$SRC"/*.swift
  if grep -n "applicationSupportDirectory\|\"com\.minij\.mac\"" "$SRC"/*.swift; then echo "ERROR: the test app would share data with the real KeyDo"; exit 1; fi
  cat > "$SRC/IslandFolders.swift" <<'SWIFT'
import Foundation
enum KeyDoIslandFolders {
    static let support: [URL] = {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("KeyDo Island", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return [folder]
    }()
}
SWIFT
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling KeyDo $VERSION ($BUILD)..."
xcrun swiftc "${SWIFT_OPT:--O}" -wmo -num-threads "$(sysctl -n hw.ncpu)" -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.0 \
  -sdk "$(xcrun --show-sdk-path --sdk macosx)" \
  "$SRC"/*.swift \
  -o "$APP/Contents/MacOS/EzMe"

cp Sources/EzMe/Resources/*.png Sources/EzMe/Resources/AppIcon.icns "$APP/Contents/Resources/"
# The notes of this build, shown by What's new after an update.
cp RELEASE_NOTES.md "$APP/Contents/Resources/WhatsNew.md"
# The AI super-resolution model (Real-ESRGAN general x4v3, converted to Core ML) is compiled here and loaded by Enhance in the Video Editor.
xcrun coremlcompiler compile Sources/EzMe/Resources/KeyDoSuperRes.mlpackage "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/Fonts"
cp Sources/EzMe/Resources/Fonts/*.ttf "$APP/Contents/Resources/Fonts/"
mkdir -p "$APP/Contents/Resources/Gifting"
cp Sources/EzMe/Resources/Gifting/*.jpg "$APP/Contents/Resources/Gifting/"
# The installed file stays EzMe.app so existing installs update in place; Finder and the menu bar show KeyDo.
mkdir -p "$APP/Contents/Resources/en.lproj"
printf '"CFBundleDisplayName" = "KeyDo";\n"CFBundleName" = "KeyDo";\n' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
if [ -n "${ISLAND_DEMO:-}" ]; then
  PB=/usr/libexec/PlistBuddy; PL="$APP/Contents/Info.plist"
  $PB -c "Set :CFBundleIdentifier com.ezme.mac.island" -c "Set :CFBundleName KeyDo Island" -c "Set :CFBundleDisplayName KeyDo Island" -c "Add :KeyDoIslandDemo bool true" -c "Delete :CFBundleURLTypes" "$PL"
  printf '"CFBundleDisplayName" = "KeyDo Island";\n"CFBundleName" = "KeyDo Island";\n' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
fi
plutil -lint "$APP/Contents/Info.plist"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  echo "Signing with $SIGN_IDENTITY (hardened runtime)"
  codesign --force --timestamp --options runtime --entitlements "EzMe.entitlements" --sign "$SIGN_IDENTITY" "$APP"
else
  echo "Signing ad-hoc (set SIGN_IDENTITY for a stable identity)"
  codesign --force --options runtime --entitlements "EzMe.entitlements" --sign - "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

# Notarize and staple when a keychain profile is available (required for Gatekeeper on downloaded apps).
# One-time setup: xcrun notarytool store-credentials "KeyDoNotarization" --apple-id <email> --team-id PY9D2VJ6VQ --password <app-specific-password>
NOTARIZATION_PROFILE="${NOTARIZATION_PROFILE:-KeyDoNotarization}"
if xcrun notarytool history --keychain-profile "$NOTARIZATION_PROFILE" &>/dev/null; then
  echo "Notarizing $APP..."
  NOTARIZE_ZIP="$OUT/EzMe-notarize-tmp.zip"
  ditto -c -k --keepParent "$APP" "$NOTARIZE_ZIP"
  xcrun notarytool submit "$NOTARIZE_ZIP" --keychain-profile "$NOTARIZATION_PROFILE" --wait | tee "$OUT/notarize.txt"
  if ! grep -q "status: Accepted" "$OUT/notarize.txt"; then
    SUB_ID="$(awk '/id:/ {print $2; exit}' "$OUT/notarize.txt")"
    echo "Apple's notarization log:"
    xcrun notarytool log "$SUB_ID" --keychain-profile "$NOTARIZATION_PROFILE" || true
    echo "ERROR: notarization was not accepted, so this build is not released."
    exit 1
  fi
  rm -f "$NOTARIZE_ZIP"
  echo "Stapling notarization ticket..."
  # Ticket propagation to Apple's CDN can lag a few seconds after --wait returns.
  for i in 1 2 3 4 5; do
    xcrun stapler staple "$APP" && break
    echo "Staple attempt $i failed (CDN not ready), retrying in 15s..."
    sleep 15
  done
else
  echo "WARNING: Keychain profile '$NOTARIZATION_PROFILE' not found — skipping notarization."
  echo "  Run: xcrun notarytool store-credentials \"$NOTARIZATION_PROFILE\" --apple-id <email> --team-id PY9D2VJ6VQ --password <app-specific-password>"
fi

ZIP="$OUT/EzMe-$VERSION-macOS.zip"
[ -z "${ISLAND_DEMO:-}" ] || ZIP="$OUT/KeyDo Island.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Built $ZIP"
