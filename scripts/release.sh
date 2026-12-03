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
# A designed install window: Plenty and Applications on a violet stage with an arrow and
# "Drag Plenty to Applications" (scripts/make-dmg-background.swift), at a fixed size with no
# toolbar or sidebar. Finder lays it out on a writable image, then it's compressed.
STAGE="build/dmg"
RW="build/Plenty-rw.dmg"
rm -rf "$STAGE" "$DMG" "$RW"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
swift scripts/make-dmg-background.swift build/dmg-art >/dev/null
tiffutil -cathidpicheck build/dmg-art/background.png build/dmg-art/background@2x.png \
  -out "$STAGE/.background/background.tiff" >/dev/null
hdiutil create -volname "Plenty $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
MOUNT="$(hdiutil attach "$RW" -readwrite -noverify -noautoopen | grep -o '/Volumes/.*$')"
DISK="$(basename "$MOUNT")"
osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$DISK"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 860, 548}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "Plenty.app" of container window to {170, 180}
    set position of item "Applications" of container window to {490, 180}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
sync
hdiutil detach "$MOUNT" -quiet || { sleep 2; hdiutil detach "$MOUNT" -force -quiet; }
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW"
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
