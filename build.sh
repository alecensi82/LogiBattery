#!/bin/zsh
# Compila LogiBattery per uso locale (firma Apple Development), la installa in /Applications e la riavvia.
# Per una versione da distribuire usa Scripts/release.sh.
set -euo pipefail
cd "${0:A:h}"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
xcodegen generate -q
xcodebuild -project LogiBattery.xcodeproj -scheme LogiBattery -configuration Release \
  -derivedDataPath build/local -allowProvisioningUpdates build | grep -E "error|BUILD" || true
pkill -x LogiBattery || true
sleep 1
rm -rf /Applications/LogiBattery.app
ditto build/local/Build/Products/Release/LogiBattery.app /Applications/LogiBattery.app
open /Applications/LogiBattery.app
echo "✓ Installata in /Applications/LogiBattery.app"
