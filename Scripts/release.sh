#!/bin/zsh
# Compila LogiBattery con il certificato Developer ID, la notarizza e la archivia.
# Uso: Scripts/release.sh [--publish]
#   --publish  crea anche la release GitHub vX.Y con LogiBattery.zip allegato (richiede gh).
#
# Risultati:
#   Release/LogiBattery-X.Y.zip            app notarizzata (archivio di ogni versione)
#   Backup/LogiBattery-X.Y-backup-DATA.zip sorgenti della versione
#
# Prerequisito, una volta sola:
#   xcrun notarytool store-credentials "muletto-notary" --team-id 9F246H82T6 --apple-id <apple-id>
set -euo pipefail
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
PROFILE=${NOTARY_PROFILE:-muletto-notary}
STAGE=build/dist
APP=$STAGE/LogiBattery.app

xcodegen generate -q
rm -rf build/release "$STAGE" && mkdir -p "$STAGE" Release Backup
xcodebuild -project LogiBattery.xcodeproj -scheme LogiBattery -configuration Release \
  -derivedDataPath build/release \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  DEVELOPMENT_TEAM=9F246H82T6 PROVISIONING_PROFILE_SPECIFIER="" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" build | grep -E "error|BUILD" || true
ditto build/release/Build/Products/Release/LogiBattery.app "$APP"
codesign --verify --deep --strict "$APP"

VERSION=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)

echo "→ Notarizzazione v$VERSION…"
ditto -c -k --keepParent "$APP" "$STAGE/notarize.zip"
xcrun notarytool submit "$STAGE/notarize.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute -v "$APP"

# Nome fisso per GitHub: .../releases/latest/download/LogiBattery.zip punta sempre all'ultima versione.
ditto -c -k --keepParent "$APP" "$STAGE/LogiBattery.zip"
cp "$STAGE/LogiBattery.zip" "Release/LogiBattery-$VERSION.zip"
echo "✓ Release/LogiBattery-$VERSION.zip"

BACKUP="Backup/LogiBattery-$VERSION-backup-$(date +%Y-%m-%d).zip"
git archive --format=zip -o "$BACKUP" HEAD
echo "✓ $BACKUP"

if [[ "${1:-}" == "--publish" ]]; then
  gh release create "v$VERSION" "$STAGE/LogiBattery.zip" --title "Logi Battery $VERSION" --generate-notes
fi
