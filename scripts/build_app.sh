#!/bin/bash
# Builds dist/easyup!.app, dist/easyup-<version>.zip and dist/easyup-<version>.dmg
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DISPLAY_NAME="easyup!"
EXEC_NAME="easyup"
BUNDLE_ID="app.easyup.mac"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="$(echo "$VERSION" | tr -cd '0-9')"
[ -n "$BUILD_NUMBER" ] || BUILD_NUMBER="1"
# Default GitHub repository for in-app updates. Change it here or override it with
# EASYUP_GITHUB_OWNER / EASYUP_GITHUB_REPO when running this script.
DEFAULT_GITHUB_OWNER="yhungkevo"
DEFAULT_GITHUB_REPO="easyup"
GITHUB_OWNER="${EASYUP_GITHUB_OWNER:-$DEFAULT_GITHUB_OWNER}"
GITHUB_REPO="${EASYUP_GITHUB_REPO:-$DEFAULT_GITHUB_REPO}"
DIST="$ROOT/dist"
APP="$DIST/$DISPLAY_NAME.app"
ASSET="easyup-$VERSION"
ZIP="$DIST/$ASSET.zip"
DMG="$DIST/$ASSET.dmg"

echo "==> Building release binary (version $VERSION)"
# Without Xcode, the default SDK in Command Line Tools has no SwiftUI macro
# plugin. The bundled MacOSX 26.x SDK compiles the same code, so use it there.
SWIFT_FLAGS=()
SDK_ROOT="/Library/Developer/CommandLineTools/SDKs"
if [ ! -d /Applications/Xcode.app ]; then
  SDK26="$(ls -d "$SDK_ROOT"/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)"
  if [ -n "$SDK26" ]; then
    echo "    Using SDK: $SDK26"
    SWIFT_FLAGS+=(--build-system native -Xswiftc -sdk -Xswiftc "$SDK26")
  fi
fi
# macOS ships bash 3.2, where an empty array fails under `set -u`.
if [ "${#SWIFT_FLAGS[@]}" -gt 0 ]; then
  swift build -c release "${SWIFT_FLAGS[@]}"
  BIN="$(swift build -c release "${SWIFT_FLAGS[@]}" --show-bin-path)/EasyUp"
else
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/EasyUp"
fi
if [ ! -x "$BIN" ]; then
  echo "error: binary not found at $BIN" >&2
  exit 1
fi

for tool in vendor/yt-dlp_macos vendor/media/ffmpeg vendor/media/ffprobe; do
  if [ ! -x "$tool" ]; then
    echo "error: $tool is missing. Run: bash scripts/fetch_tools.sh" >&2
    exit 1
  fi
done
if [ ! -f assets/AppIcon.icns ]; then
  echo "error: assets/AppIcon.icns is missing. Run: python3 scripts/make_icon.py" >&2
  exit 1
fi

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXEC_NAME"
cp vendor/yt-dlp_macos "$APP/Contents/Resources/yt-dlp"
cp vendor/media/ffmpeg "$APP/Contents/Resources/ffmpeg"
cp vendor/media/ffprobe "$APP/Contents/Resources/ffprobe"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
chmod +x "$APP/Contents/MacOS/$EXEC_NAME" "$APP/Contents/Resources/yt-dlp" \
         "$APP/Contents/Resources/ffmpeg" "$APP/Contents/Resources/ffprobe"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>${DISPLAY_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${DISPLAY_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>EasyUpGitHubOwner</key>
    <string>${GITHUB_OWNER}</string>
    <key>EasyUpGitHubRepo</key>
    <string>${GITHUB_REPO}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.video</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 easyup!</string>
</dict>
</plist>
PLIST

echo "==> Signing (ad-hoc)"
codesign --force --sign - "$APP/Contents/Resources/yt-dlp"
codesign --force --sign - "$APP/Contents/Resources/ffmpeg"
codesign --force --sign - "$APP/Contents/Resources/ffprobe"
codesign --force --sign - "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "==> Building ZIP (used by the in-app updater)"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

echo "==> Building DMG"
STAGE="$DIST/dmg-stage"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$DISPLAY_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
VERIFY_LOG="$DIST/dmg-verify.log"
VERIFY_OK=""
for attempt in 1 2 3; do
  if hdiutil verify "$DMG" >"$VERIFY_LOG" 2>&1; then
    VERIFY_OK=1
    tail -1 "$VERIFY_LOG"
    break
  fi
  echo "hdiutil verify failed (attempt $attempt), retrying..." >&2
  sleep 2
done
rm -f "$VERIFY_LOG"
if [ -z "$VERIFY_OK" ]; then
  echo "error: DMG verification failed" >&2
  exit 1
fi
echo "APP: $APP"
echo "ZIP: $ZIP"
echo "DMG: $DMG"
