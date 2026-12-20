#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
if [[ "${sdk%%.*}" -lt 26 ]]; then
  echo "Select Xcode 26 or later to build CordPeek with Liquid Glass." >&2
  exit 1
fi
echo "Building CordPeek with iOS SDK $sdk"
mkdir -p build
xcrun swiftc Shared/Server.swift Shared/Language.swift Shared/Activity.swift Shared/Connection.swift Shared/WidgetSettings.swift Tests/Check.swift -o build/check
build/check
xcodegen generate
xcodebuild -project CordPeek.xcodeproj -scheme CordPeek \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
stage="$(mktemp -d)"
mkdir "$stage/Payload"
app="$stage/Payload/CordPeek.app"
ditto build/DerivedData/Build/Products/Release-iphoneos/CordPeek.app "$app"
test -x "$app/CordPeek"
test -x "$app/PlugIns/PeekWidget.appex/PeekWidget"
# Preserve the App Group in both signatures so SideStore can provision it on re-sign.
for bundle in "$app/PlugIns/PeekWidget.appex" "$app"; do
  codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements Shared/CordPeek.entitlements "$bundle"
  codesign --verify --strict "$bundle"
  codesign --display --entitlements - "$bundle" > "$stage/entitlements.plist"
  python3 - "$stage/entitlements.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    groups = plistlib.load(f)['com.apple.security.application-groups']
if groups != ['group.dev.personal.discordpeek.shared']:
    raise SystemExit("Missing CordPeek App Group")
PY
done
ditto -c -k --keepParent "$stage/Payload" build/CordPeek.ipa
unzip -tq build/CordPeek.ipa
python3 Tests/check_ipa.py build/CordPeek.ipa
