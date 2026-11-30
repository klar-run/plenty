#!/bin/bash
# Builds a signed, notarized build/Headroom.dmg for a GitHub release.
#
# One-time setup (stores your Apple ID app-specific password in the Keychain):
#   xcrun notarytool store-credentials headroom-notary --apple-id <your Apple ID> --team-id Q7Y7BNH2BT
#
# Release steps:
#   1. Bump CFBundleShortVersionString (and CFBundleVersion) in Resources/Info.plist.
#   2. scripts/release.sh
#   3. gh release create v<version> build/Headroom.dmg --title "Headroom <version>" --notes-file <notes>
#
# The website's Download button points at releases/latest, so it picks up the new release.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Developer ID Application: QuattroTech OU (Q7Y7BNH2BT)}"
PROFILE="${NOTARY_PROFILE:-headroom-notary}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
APP="build/Headroom.app"
DMG="build/Headroom-$VERSION.dmg"

echo "▸ Building Headroom $VERSION (Apple silicon + Intel)"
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
hdiutil create -volname "Headroom $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "▸ Notarizing (takes a few minutes)"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"

echo "▸ Checking Gatekeeper accepts it"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

cp "$DMG" build/Headroom.dmg
echo
echo "Ready: build/Headroom.dmg (Headroom $VERSION)"
shasum -a 256 build/Headroom.dmg
