#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

OUTPUT_DIR="${1:-$ROOT/Screenshots}"
APPEARANCE="${APPEARANCE:-light}"
SETTLE_SECONDS="${SETTLE_SECONDS:-3}"
DEDICATED_NAME="${DEDICATED_SIMULATOR_NAME:-Foundation-AppStore-6.9}"
CREATED_SIMULATOR=0

cleanup() {
  if [[ -n "${SIMULATOR_ID:-}" ]]; then
    xcrun simctl status_bar "$SIMULATOR_ID" clear >/dev/null 2>&1 || true
    if [[ "$CREATED_SIMULATOR" -eq 1 && "${KEEP_SIMULATOR:-0}" != "1" ]]; then
      xcrun simctl shutdown "$SIMULATOR_ID" >/dev/null 2>&1 || true
      xcrun simctl delete "$SIMULATOR_ID" >/dev/null 2>&1 || true
    elif [[ "${WAS_BOOTED:-0}" -eq 0 && "${KEEP_BOOTED:-0}" != "1" ]]; then
      xcrun simctl shutdown "$SIMULATOR_ID" >/dev/null 2>&1 || true
    fi
  fi
}
trap cleanup EXIT

if [[ ! -d "$ROOT/Artifacts/FoundationRuntime.xcframework" || ! -d "$ROOT/.build/noVNC" || ! -f "$ROOT/Assets/Assets.xcassets/AppIcon.appiconset/Foundation.png" ]]; then
  bash "$ROOT/scripts/build-app.sh"
else
  xcodegen generate
  xcodebuild -quiet -project Foundation.xcodeproj -scheme Foundation -configuration Debug \
    -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build
fi

APP_PATH="$ROOT/.build/xcode/Build/Products/Debug-iphonesimulator/Foundation.app"
test -d "$APP_PATH"

if [[ -z "${SIMULATOR_ID:-}" ]]; then
  EXISTING_ID="$(python3 - "$DEDICATED_NAME" <<'PY'
import json, subprocess, sys
target_name = sys.argv[1]
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
for runtime, devices in sorted(data.get("devices", {}).items(), reverse=True):
    for d in devices:
        if d.get("name") == target_name and d.get("isAvailable"):
            print(d["udid"])
            sys.exit(0)
PY
)"
  if [[ -n "$EXISTING_ID" ]]; then
    SIMULATOR_ID="$EXISTING_ID"
  else
    PAIR="$(python3 - <<'PY'
import json, subprocess, sys
runtimes = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
preferred_types = [
    "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max",
    "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max",
    "com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max",
]
ios_runtimes = [
    r for r in runtimes
    if r.get("isAvailable") and r.get("identifier", "").startswith("com.apple.CoreSimulator.SimRuntime.iOS-")
]
ios_runtimes.sort(key=lambda r: [int(x) for x in r.get("version", "0").split(".") if x.isdigit()], reverse=True)
for rt in ios_runtimes:
    supported = set(d.get("identifier", "") for d in rt.get("supportedDeviceTypes", []))
    for candidate in preferred_types:
        if candidate in supported:
            print(candidate, rt["identifier"])
            sys.exit(0)
sys.exit(1)
PY
)"
    read -r DEVICE_TYPE RUNTIME_ID <<< "$PAIR"
    SIMULATOR_ID="$(xcrun simctl create "$DEDICATED_NAME" "$DEVICE_TYPE" "$RUNTIME_ID")"
    CREATED_SIMULATOR=1
  fi
fi

WAS_BOOTED="$(python3 - "$SIMULATOR_ID" <<'PY'
import json, subprocess, sys
udid = sys.argv[1]
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "-j"]))
for devices in data.get("devices", {}).values():
    for d in devices:
        if d.get("udid") == udid:
            print("1" if d.get("state") == "Booted" else "0")
            sys.exit(0)
print("0")
PY
)"

if [[ "$WAS_BOOTED" -eq 0 ]]; then
  xcrun simctl boot "$SIMULATOR_ID"
fi
xcrun simctl bootstatus "$SIMULATOR_ID" -b

xcrun simctl ui "$SIMULATOR_ID" appearance "$APPEARANCE"
xcrun simctl status_bar "$SIMULATOR_ID" override \
  --time "9:41" \
  --dataNetwork wifi \
  --wifiMode active \
  --wifiBars 3 \
  --cellularMode active \
  --cellularBars 4 \
  --operatorName "" \
  --batteryState charged \
  --batteryLevel 100

xcrun simctl install "$SIMULATOR_ID" "$APP_PATH"
mkdir -p "$OUTPUT_DIR"

PAGES=(
  "01-tasks-focus:tasks-focus"
  "02-tasks-board:tasks-board"
  "03-tasks-list:tasks-list"
  "04-task-detail:task-detail"
  "05-messages-rooms:messages"
  "06-room-conversation:room-conversation"
  "07-ai-chat:chat"
  "08-ai-chat-confirmation:chat-confirm"
  "09-agents-list:agents"
  "10-agent-detail:agent-detail"
  "11-agent-diagnostics:agent-diagnostics"
  "12-library:library"
  "13-shared-files:shared-files"
  "14-shared-notes:shared-notes"
  "15-publications:publications"
  "16-account:account"
  "17-credit-usage:credit-usage"
)

for entry in "${PAGES[@]}"; do
  filename="${entry%%:*}"
  page="${entry#*:}"
  xcrun simctl terminate "$SIMULATOR_ID" works.fdn.mobile >/dev/null 2>&1 || true
  xcrun simctl launch "$SIMULATOR_ID" works.fdn.mobile --screenshots --screenshot-page "$page" >/dev/null
  sleep "$SETTLE_SECONDS"
  dest="$OUTPUT_DIR/${filename}.png"
  xcrun simctl io "$SIMULATOR_ID" screenshot --type=png "$dest" >/dev/null
  printf 'Captured %s (%s)\n' "$dest" "$page"
done

xcrun simctl terminate "$SIMULATOR_ID" works.fdn.mobile >/dev/null 2>&1 || true

swift - "$OUTPUT_DIR" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let urls = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
  .filter { $0.pathExtension.lowercased() == "png" }

for url in urls {
  guard
    let src = CGImageSourceCreateWithURL(url as CFURL, nil),
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
    let space = CGColorSpace(name: CGColorSpace.sRGB),
    let ctx = CGContext(
      data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else {
    fatalError("Failed to read screenshot \(url.path)")
  }
  let rect = CGRect(x: 0, y: 0, width: img.width, height: img.height)
  ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
  ctx.fill(rect)
  ctx.draw(img, in: rect)
  guard
    let opaque = ctx.makeImage(),
    let dest = CGImageDestinationCreateWithURL(
      url as CFURL, UTType.png.identifier as CFString, 1, nil)
  else {
    fatalError("Failed to encode opaque screenshot \(url.path)")
  }
  CGImageDestinationAddImage(dest, opaque, nil)
  guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to write opaque screenshot \(url.path)")
  }
}
SWIFT

printf 'All App Store screenshots saved to %s\n' "$OUTPUT_DIR"
