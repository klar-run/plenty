#!/bin/bash
# Builds build/Headroom.app (ad-hoc signed, for local use).
# Usage: scripts/build-app.sh [debug|release]   (default: release)
#        UNIVERSAL=1 scripts/build-app.sh       builds for Apple silicon and Intel (used by release.sh)
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Headroom.app"

ARCH_FLAGS=()
if [ "${UNIVERSAL:-0}" = "1" ]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

if [ ! -f build/AppIcon.icns ] || [ scripts/make-icon.swift -nt build/AppIcon.icns ]; then
  scripts/make-icon.sh
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Headroom" "$APP/Contents/MacOS/Headroom"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
if [ -d Resources/Sounds ]; then cp -R Resources/Sounds "$APP/Contents/Resources/Sounds"; fi

codesign --force --sign - --timestamp=none "$APP"

# macOS caches app icons per bundle path. Touch the bundle and re-register it so Finder and the
# Dock pick up a changed icon.
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
echo "Built $APP"
