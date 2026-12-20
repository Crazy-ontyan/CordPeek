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
xcrun swiftc Shared/Server.swift Shared/Language.swift Shared/Activity.swift Shared/Connection.swift Tests/Check.swift -o build/check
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
ditto -c -k --keepParent "$stage/Payload" build/CordPeek.ipa
unzip -tq build/CordPeek.ipa
python3 Tests/check_ipa.py build/CordPeek.ipa
