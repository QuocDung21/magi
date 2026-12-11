#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/Magi.xcodeproj"
SCHEME="Magi Release"
CONFIGURATION="Release"
VERSION="${VERSION:-0.0.1-beta.1}"
ARCH="arm64"
DERIVED_DATA="${DERIVED_DATA:-/tmp/MagiBetaDerivedData}"
DIST_DIR="$ROOT_DIR/dist"
STAGING_DIR="$DERIVED_DATA/dmg-staging"
ARTIFACT_BASE="Magi-${VERSION}-${ARCH}"
ARCHIVE_PATH="$DIST_DIR/${ARTIFACT_BASE}.xcarchive"

echo ">>> [1/5] Archiving Magi Beta ${VERSION} (${ARCH}, ${CONFIGURATION})..."
rm -rf "$DERIVED_DATA" "$ARCHIVE_PATH"
mkdir -p "$DIST_DIR"

xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=macOS,arch=${ARCH}" \
  -archivePath "$ARCHIVE_PATH" \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS="$ARCH" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="-" \
  DEVELOPMENT_TEAM=""

APP_PATH="$ARCHIVE_PATH/Products/Applications/Magi.app"
DSYM_PATH="$ARCHIVE_PATH/dSYMs/Magi.app.dSYM"

if [[ ! -d "$APP_PATH" ]]; then
  echo "ERROR: Magi.app not found inside archive at $APP_PATH" >&2
  exit 1
fi

echo ">>> [2/5] Verifying archived binary, dSYM & ad-hoc signature..."
lipo -info "$APP_PATH/Contents/MacOS/Magi"
if [[ -d "$DSYM_PATH" ]]; then
  dwarfdump --uuid "$DSYM_PATH"
fi
codesign --force --deep --sign - "$APP_PATH"
codesign --verify --deep --strict "$APP_PATH"

echo ">>> [3/5] Packaging ZIP (${ARTIFACT_BASE}.zip)..."
ZIP_PATH="$DIST_DIR/${ARTIFACT_BASE}.zip"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

echo ">>> [4/5] Packaging DMG (${ARTIFACT_BASE}.dmg)..."
DMG_PATH="$DIST_DIR/${ARTIFACT_BASE}.dmg"
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_PATH" "$STAGING_DIR/Magi.app"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create \
  -volname "Magi ${VERSION}" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

echo ">>> [5/5] Generating SHA-256 checksums..."
CHECKSUM_PATH="$DIST_DIR/${ARTIFACT_BASE}.sha256"
(
  cd "$DIST_DIR"
  shasum -a 256 "${ARTIFACT_BASE}.dmg" "${ARTIFACT_BASE}.zip" > "$CHECKSUM_PATH"
)

echo ""
echo ">>> Beta archive & release artifacts ready in: $DIST_DIR"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$CHECKSUM_PATH"
du -sh "$ARCHIVE_PATH"
cat "$CHECKSUM_PATH"
