#!/bin/zsh
# Compila LogiBattery con il certificato Developer ID, la notarizza e crea lo zip da distribuire.
# Uso: scripts/release.sh [--publish]
#   --publish  crea anche la release GitHub vX.Y con lo zip allegato (richiede gh).
# Prerequisito, una volta sola:
#   xcrun notarytool store-credentials "muletto-notary" --team-id 9F246H82T6 --apple-id <apple-id>
set -euo pipefail
cd "${0:A:h}/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
PROFILE=${NOTARY_PROFILE:-muletto-notary}
OUT=dist
APP=$OUT/LogiBattery.app

xcodegen generate -q
rm -rf build/release "$OUT" && mkdir -p "$OUT"
xcodebuild -project LogiBattery.xcodeproj -scheme LogiBattery -configuration Release \
  -derivedDataPath build/release \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  DEVELOPMENT_TEAM=9F246H82T6 PROVISIONING_PROFILE_SPECIFIER="" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" build | grep -E "error|BUILD" || true
ditto build/release/Build/Products/Release/LogiBattery.app "$APP"
codesign --verify --deep --strict "$APP"

VERSION=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)
# Nome fisso: così .../releases/latest/download/LogiBattery.zip punta sempre all'ultima versione.
ZIP=$OUT/LogiBattery.zip

echo "→ Notarizzazione v$VERSION…"
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute -v "$APP"
rm "$OUT/notarize.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "✓ $ZIP"

if [[ "${1:-}" == "--publish" ]]; then
  gh release create "v$VERSION" "$ZIP" --title "Logi Battery $VERSION" --generate-notes
fi
