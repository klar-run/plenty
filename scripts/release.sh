#!/bin/bash
# Builds a signed, notarized build/Plenty.dmg for a GitHub release.
#
# Full steps, including setting up another Mac: docs/RELEASING.md
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Developer ID Application: QuattroTech OU (Q7Y7BNH2BT)}"
PROFILE="${NOTARY_PROFILE:-headroom-notary}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
APP="build/Plenty.app"
DMG="build/Plenty-$VERSION.dmg"

echo "▸ Building Plenty $VERSION (Apple silicon + Intel)"
swift test
UNIVERSAL=1 scripts/build-app.sh release

echo "▸ Signing with hardened runtime"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "▸ Making the disk image"
STAGE="build/dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Plenty $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "▸ Notarizing (takes a few minutes)"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"

echo "▸ Checking Gatekeeper accepts it"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

cp "$DMG" build/Plenty.dmg
echo
echo "Ready: build/Plenty.dmg (Plenty $VERSION)"
shasum -a 256 build/Plenty.dmg
