#!/bin/bash
# Build AutoShut: compile, strip Finder-xattr detritus, then ad-hoc sign.
# Usage: ./build.sh [Debug|Release]   (default Release)
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-Release}"
DERIVED="$(pwd)/build"
APP="$DERIVED/Build/Products/$CONFIG/AutoShut.app"

echo "==> Generating project (if needed)"
xcodegen generate >/dev/null

echo "==> Building ($CONFIG)"
xcodebuild \
  -project AutoShut.xcodeproj \
  -scheme AutoShut \
  -configuration "$CONFIG" \
  -derivedDataPath "$DERIVED" \
  build 2>&1 | tail -5

echo "==> Stripping Finder/inherited xattrs from bundle"
xattr -cr "$APP" 2>/dev/null || true
find "$APP" -name "*.DS_Store" -delete 2>/dev/null || true

echo "==> Ad-hoc signing"
codesign --force --sign - --timestamp=none "$APP"

echo "==> Verifying"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Signature|Identifier" || true

echo ""
echo "✅ Done: $APP"
echo "    Launch it with:  open \"$APP\""
