#!/usr/bin/env bash
# Builds Cadence.app, installs it in /Applications and opens it.
#   ./build.sh               build + install + launch
#   ./build.sh --no-install  just build into ./build/Cadence.app
# To get the newest release and rebuild, run ./update.sh instead.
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

# The version, and where this copy came from, so Cadence can look for newer releases (Updates.swift, update.sh).
# A release is a tag vX.Y.Z; between releases the version reads "v0.2.0 + 3 changes".
PLIST="$APP/Contents/Info.plist"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  DESC=$(git describe --tags --long --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null || true)
  if [[ $DESC =~ ^v([0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)-g[0-9a-f]+$ ]]; then
    SHORT=${BASH_REMATCH[1]} N=${BASH_REMATCH[2]}
    if [[ $N == 0 ]]; then VERSION="v$SHORT"; elif [[ $N == 1 ]]; then VERSION="v$SHORT + 1 change"; else VERSION="v$SHORT + $N changes"; fi
  else
    SHORT="0.0.0" VERSION=$(git rev-parse --short HEAD)
  fi
  [[ -n "$(git status --porcelain --untracked-files=no)" ]] && VERSION="$VERSION (edited)"
  plutil -replace CFBundleShortVersionString -string "$SHORT" "$PLIST"
  plutil -replace CFBundleVersion -string "$(git rev-list --count HEAD)" "$PLIST"
  plutil -replace CadenceVersion -string "$VERSION" "$PLIST"
  plutil -replace CadenceCommit -string "$(git rev-parse HEAD)" "$PLIST"
  plutil -replace CadenceSourceDir -string "$(pwd -P)" "$PLIST"
fi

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
