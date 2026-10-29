#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
bash scripts/build-runtime.sh
swift "$ROOT/../fdn-ui-macos/scripts/generate-icon.swift" "$ROOT/.build/Foundation.iconset"
/usr/bin/ditto "$ROOT/.build/Foundation.iconset/icon_512x512@2x.png" "$ROOT/Assets/Assets.xcassets/AppIcon.appiconset/Foundation.png"
xcodegen generate
xcodebuild -project Foundation.xcodeproj -scheme Foundation -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build
printf 'Development simulator app: %s\n' "$ROOT/.build/xcode/Build/Products/Debug-iphonesimulator/Foundation.app"
