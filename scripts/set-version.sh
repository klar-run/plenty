#!/bin/bash
# Sets the app version and bumps the build number.
# Usage: scripts/set-version.sh 0.1.1
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?Usage: scripts/set-version.sh <version, e.g. 0.1.1>}"
PLIST=Resources/Info.plist
BUILD=$(( $(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$PLIST") + 1 ))
/usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set CFBundleVersion $BUILD" "$PLIST"
echo "Headroom $VERSION (build $BUILD)"
