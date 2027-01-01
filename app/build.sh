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
# A build only for the page test goes to its own folder, so the copy that is open and its permissions stay as they are.
if [ -n "${OUT_DIR:-}" ] && [ -f ../test-only.txt ]; then OUT="$OUT_DIR/KeyDo-page-test"; mkdir -p "$OUT"; TEST_ONLY=1; fi
APP="$OUT/KeyDoDev.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Test builds on a developer's own Mac can ask for the fast, finished version with this flag file (git ignores it).
if [ -n "${OUT_DIR:-}" ] && [ -f ../fast-build-wanted.txt ]; then SWIFT_OPT="-O"; fi
echo "Compiling KeyDo $VERSION ($BUILD)..."
# A line the compiler cannot make sense of is given up after two minutes in a test build, instead of ten.
SLOW=(); [ -n "${OUT_DIR:-}" ] && SLOW=(-Xfrontend -solver-expression-time-threshold=120)
xcrun swiftc "${SWIFT_OPT:--O}" ${SLOW[@]+"${SLOW[@]}"} -wmo -num-threads "$(sysctl -n hw.ncpu)" -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.0 \
  -sdk "$(xcrun --show-sdk-path --sdk macosx)" \
  Sources/EzMe/*.swift \
  -o "$APP/Contents/MacOS/EzMe"

cp Sources/EzMe/Resources/*.png Sources/EzMe/Resources/AppIcon.icns "$APP/Contents/Resources/"
# The notes of this build, shown by What's new after an update.
cp RELEASE_NOTES.md "$APP/Contents/Resources/WhatsNew.md"
# The AI super-resolution model (Real-ESRGAN general x4v3, converted to Core ML) is compiled here and loaded by Enhance in the Video Editor.
xcrun coremlcompiler compile Sources/EzMe/Resources/KeyDoSuperRes.mlpackage "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/Fonts"
cp Sources/EzMe/Resources/Fonts/*.ttf "$APP/Contents/Resources/Fonts/"
# The card studio (EzMeCards.swift): a small page with its own fonts, no network.
cp -R Sources/EzMe/Resources/Cards "$APP/Contents/Resources/Cards"
# The tool library (EzMeToolBox.swift): plain JavaScript, checked by tests/tools-test.js.
cp -R Sources/EzMe/Resources/Tools "$APP/Contents/Resources/Tools"
# KeyDo's own voice (EzMeVoiceHere.swift): a small program next to the app, with Microsoft's ONNX Runtime (MIT). The speech model itself is fetched once by the app.
cp -R Sources/EzMe/Resources/Voice "$APP/Contents/Resources/Voice"
ORT=1.22.0; ORT_SUM=cab6dcbd77e7ec775390e7b73a8939d45fec3379b017c7cb74f5b204c1a1cc07
ORT_DIR="${KEYDO_CACHE:-$HOME/Library/Caches/KeyDoBuild}"; ORT_ZIP="$ORT_DIR/onnxruntime-osx-arm64-$ORT.tgz"
mkdir -p "$ORT_DIR"
[ "$(shasum -a 256 "$ORT_ZIP" 2>/dev/null | cut -d' ' -f1)" = "$ORT_SUM" ] || curl -fsSL -o "$ORT_ZIP" "https://github.com/microsoft/onnxruntime/releases/download/v$ORT/onnxruntime-osx-arm64-$ORT.tgz" || true
if [ "$(shasum -a 256 "$ORT_ZIP" 2>/dev/null | cut -d' ' -f1)" = "$ORT_SUM" ]; then
  tar -xzf "$ORT_ZIP" -C "$ORT_DIR" "onnxruntime-osx-arm64-$ORT/include" "onnxruntime-osx-arm64-$ORT/lib/libonnxruntime.$ORT.dylib" "onnxruntime-osx-arm64-$ORT/lib/libonnxruntime.dylib"
  mkdir -p "$APP/Contents/Helpers"
  cp "$ORT_DIR/onnxruntime-osx-arm64-$ORT/lib/libonnxruntime.$ORT.dylib" "$APP/Contents/Helpers/"
  xcrun clang++ -std=c++17 -O2 -target arm64-apple-macos14.0 -isysroot "$(xcrun --show-sdk-path --sdk macosx)" -I"$ORT_DIR/onnxruntime-osx-arm64-$ORT/include" Sources/VoiceHelper/main.cc \
    -L"$ORT_DIR/onnxruntime-osx-arm64-$ORT/lib" -lonnxruntime -Wl,-rpath,@executable_path -o "$APP/Contents/Helpers/KeyDoVoice"
else
  echo "WARNING: the voice engine could not be fetched. This build speaks with the Mac's own voice."
fi
mkdir -p "$APP/Contents/Resources/Gifting"
cp Sources/EzMe/Resources/Gifting/*.jpg "$APP/Contents/Resources/Gifting/"
# The installed file stays EzMe.app so existing installs update in place; Finder and the menu bar show KeyDo.
mkdir -p "$APP/Contents/Resources/en.lproj"
printf '"CFBundleDisplayName" = "KeyDo Dev";\n"CFBundleName" = "KeyDo Dev";\n' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  echo "Signing with $SIGN_IDENTITY (hardened runtime)"
  [ -d "$APP/Contents/Helpers" ] && codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP"/Contents/Helpers/*
  codesign --force --timestamp --options runtime --entitlements "EzMe.entitlements" --sign "$SIGN_IDENTITY" "$APP"
else
  echo "Signing ad-hoc (set SIGN_IDENTITY for a stable identity)"
  # Without a developer identity the helper goes without the hardened runtime, or macOS would not let it load the engine next to it.
  [ -d "$APP/Contents/Helpers" ] && codesign --force --sign - "$APP"/Contents/Helpers/*
  codesign --force --options runtime --entitlements "EzMe.entitlements" --sign - "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

# Notarize and staple when a keychain profile is available (required for Gatekeeper on downloaded apps).
# One-time setup: xcrun notarytool store-credentials "KeyDoNotarization" --apple-id <email> --team-id PY9D2VJ6VQ --password <app-specific-password>
NOTARIZATION_PROFILE="${NOTARIZATION_PROFILE:-KeyDoDevNotarization}"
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

ZIP="$OUT/KeyDoDev-$VERSION-macOS.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
# A copy to send to someone, next to the repository's files (git ignores the folder). Only when asked for.
if [ -n "${OUT_DIR:-}" ] && [ -f ../share-wanted.txt ]; then mkdir -p ../share && ditto -c -k --norsrc --noextattr --keepParent "$APP" ../share/KeyDoDev.zip; fi
# A test build can also draw every page for checking (see tests/mac-page-shots.sh). Only when asked for.
if [ -n "${OUT_DIR:-}" ] && [ -f ../shots-wanted.txt ]; then bash tests/mac-page-shots.sh "$APP" ../_shots || true; fi
if [ -n "${TEST_ONLY:-}" ]; then echo "Test build finished"; exit 0; fi
echo "Built $ZIP"
