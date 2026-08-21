#!/bin/bash
# Build Folio in Release and package it as a distributable .dmg.
#
#   ./scripts/make-dmg.sh                    # ad-hoc signed (Gatekeeper will warn)
#   ./scripts/make-dmg.sh "Developer ID Application: Your Name (TEAMID)"
#
# With a Developer ID passed, the app is re-signed with the hardened runtime so it
# can then be notarized (see the notarize step printed at the end).

set -euo pipefail

IDENTITY="${1:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Build/Products/Release/Folio.app"
STAGE="$BUILD/dmg"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$ROOT/Config/Info.plist" 2>/dev/null || echo 1.0)"
[ "$VERSION" = '$(MARKETING_VERSION)' ] && VERSION=1.0
DMG="$ROOT/Folio-$VERSION.dmg"

echo "==> Building Release"
xcodebuild -project "$ROOT/Folio.xcodeproj" -scheme Folio \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$BUILD" build

if [ -n "$IDENTITY" ]; then
  echo "==> Signing with: $IDENTITY"
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$ROOT/Config/Folio.entitlements" \
    --sign "$IDENTITY" "$APP"
fi

echo "==> Staging"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "==> Creating DMG"
hdiutil create -volname "Folio" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DMG"
rm -rf "$STAGE"

codesign --verify --deep --strict "$DMG" 2>/dev/null || true
echo
echo "Built: $DMG  ($(du -h "$DMG" | cut -f1))"

if [ -z "$IDENTITY" ]; then
  echo
  echo "NOTE: ad-hoc signed. On another Mac this is blocked by Gatekeeper;"
  echo "      the user must right-click the app > Open, or allow it in"
  echo "      System Settings > Privacy & Security."
else
  echo
  echo "Next, notarize:"
  echo "  xcrun notarytool submit \"$DMG\" --keychain-profile Folio --wait"
  echo "  xcrun stapler staple \"$DMG\""
fi
