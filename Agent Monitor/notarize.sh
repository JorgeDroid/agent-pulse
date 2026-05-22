#!/bin/bash
# Usage: ./notarize.sh
#
# Prerequisites (one-time setup):
#   xcrun notarytool store-credentials "notarytool-profile" \
#     --apple-id "your@email.com" \
#     --team-id "D383VT37WT" \
#     --password "<app-specific-password>"
#   (Generate an app-specific password at appleid.apple.com)

set -euo pipefail

SCHEME="Agent Pulse"
PROJECT="Agent Pulse.xcodeproj"
APP_NAME="Agent Pulse"
TEAM_ID="D383VT37WT"
BUILD_DIR="$(pwd)/build"
ARCHIVE_PATH="$BUILD_DIR/$APP_NAME.xcarchive"
EXPORT_PATH="$BUILD_DIR/export"
APP_PATH="$EXPORT_PATH/$APP_NAME.app"
ZIP_PATH="$BUILD_DIR/$APP_NAME.zip"
DMG_PATH="$BUILD_DIR/$APP_NAME.dmg"
KEYCHAIN_PROFILE="notarytool-profile"

echo "==> Cleaning build dir"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Archiving"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  -destination "platform=macOS" \
  CODE_SIGN_STYLE=Automatic \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  | xcpretty 2>/dev/null || true

echo "==> Exporting with Developer ID"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "ExportOptions.plist"

echo "==> Zipping for notarization"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Submitting to Apple notarization service"
xcrun notarytool submit "$ZIP_PATH" \
  --keychain-profile "$KEYCHAIN_PROFILE" \
  --team-id "$TEAM_ID" \
  --wait

echo "==> Stapling ticket"
xcrun stapler staple "$APP_PATH"

echo "==> Creating DMG"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$APP_PATH" \
  -ov -format UDZO \
  "$DMG_PATH"

echo ""
echo "Done!"
echo "  App:  $APP_PATH"
echo "  DMG:  $DMG_PATH"
