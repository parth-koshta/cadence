#!/usr/bin/env bash
# Builds Cadence.app, installs it in /Applications and opens it.
#   ./build.sh               build + install + launch
#   ./build.sh --no-install  just build into ./build/Cadence.app
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Cadence"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL=1
[[ "${1:-}" == "--no-install" ]] && INSTALL=0

if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Swift isn't installed yet. Run this, accept the prompt, then run ./build.sh again:"
  echo "    xcode-select --install"
  exit 1
fi

echo "→ Compiling (the first build takes a minute or two)…"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "→ Packaging $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"

ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

# A local (ad-hoc) signature: macOS needs the app signed to deliver its notifications.
codesign --force --sign - "$APP"

if [[ $INSTALL == 1 ]]; then
  echo "→ Installing to /Applications"
  pkill -x "$APP_NAME" 2>/dev/null || true
  sleep 1
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  open "/Applications/$APP_NAME.app"
  echo "✓ Cadence is running. Look for its icon in your menu bar, and click Allow when it asks about notifications."
else
  echo "✓ Built $APP"
fi
