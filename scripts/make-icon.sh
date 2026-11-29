#!/bin/bash
# Renders the icon and packs it into build/AppIcon.icns.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
swift scripts/make-icon.swift build/icon-1024.png

ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z "$d" "$d" build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o build/AppIcon.icns
echo "Wrote build/AppIcon.icns"
