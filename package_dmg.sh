#!/bin/bash
# Build a distributable AutoShut.dmg (drag AutoShut into Applications).
set -euo pipefail
cd "$(dirname "$0")"

# 1. Build the signed Release app.
./build.sh Release >/dev/null
APP="build/Build/Products/Release/AutoShut.app"

# 2. Assemble a staging folder with the app + Applications alias.
STAGE="build/dmg-staging"
DMG="AutoShut.dmg"
VOLNAME="AutoShut"
SRC_SIZE=$(du -sm "$APP" | cut -f1)
SIZE_MB=$(( SRC_SIZE + 60 ))   # headroom for the HFS+/APFS container

rm -rf "$STAGE" "$DMG" "build/$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/AutoShut.app"
ln -s /Applications "$STAGE/Applications"

# 3. Create a compressed DMG directly from the staging folder.
hdiutil create -volname "$VOLNAME" -srcfolder "$STAGE" -ov \
    -format UDZO -imagekey zlib-level=9 "build/$DMG" >/dev/null

# Clean up the intermediate.
rm -rf "$STAGE"

echo ""
echo "✅ DMG 已生成: $(pwd)/build/$DMG  ($(du -h "build/$DMG" | cut -f1))"
echo "   双击它即可把 AutoShut 拖进 Applications。"
