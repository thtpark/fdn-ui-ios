#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FOUNDATION="$(cd "$ROOT/../fdn" && pwd)"
mkdir -p "$ROOT/.build/runtime" "$ROOT/Artifacts"
VERSION="$(tr -d '\r\n' < "$FOUNDATION/VERSION")"
COMMIT="$(git -C "$FOUNDATION" rev-parse HEAD)"
if ! git -C "$FOUNDATION" diff --quiet || test -n "$(git -C "$FOUNDATION" ls-files --others --exclude-standard)"; then
  COMMIT="$COMMIT-dirty"
fi

build_slice() {
  local name="$1" sdk="$2" os="$3" target="$4"
  local output="$ROOT/.build/runtime/$name"
  local sysroot
  sysroot="$(xcrun --sdk "$sdk" --show-sdk-path)"
  mkdir -p "$output/Headers"
  (
    cd "$FOUNDATION"
    GOOS="$os" GOARCH=arm64 CGO_ENABLED=1 CC=/usr/bin/clang SDKROOT="$sysroot" \
      CGO_CFLAGS="-target $target -isysroot $sysroot" \
      CGO_LDFLAGS="-target $target -isysroot $sysroot" \
      go build -trimpath -buildvcs=false -buildmode=c-archive \
        -ldflags "-s -w -X github.com/thtpark/fdn/internal/domain.Version=$VERSION-dev -X github.com/thtpark/fdn/internal/domain.Commit=$COMMIT" \
        -o "$output/libFoundationRuntime.a" ./mobile/capi
  )
  /usr/bin/ditto "$output/libFoundationRuntime.h" "$output/Headers/FoundationRuntime.h"
  /usr/bin/ditto "$ROOT/scripts/module.modulemap" "$output/Headers/module.modulemap"
}

build_slice ios-arm64 iphoneos ios arm64-apple-ios17.0
build_slice ios-arm64-simulator iphonesimulator ios arm64-apple-ios17.0-simulator
build_slice macos-arm64 macosx darwin arm64-apple-macos14.0

STAGE="$(mktemp -d "$ROOT/.build/runtime/framework.XXXXXX")"
xcodebuild -create-xcframework \
  -library "$ROOT/.build/runtime/ios-arm64/libFoundationRuntime.a" -headers "$ROOT/.build/runtime/ios-arm64/Headers" \
  -library "$ROOT/.build/runtime/ios-arm64-simulator/libFoundationRuntime.a" -headers "$ROOT/.build/runtime/ios-arm64-simulator/Headers" \
  -library "$ROOT/.build/runtime/macos-arm64/libFoundationRuntime.a" -headers "$ROOT/.build/runtime/macos-arm64/Headers" \
  -output "$STAGE/FoundationRuntime.xcframework"
/usr/bin/ditto "$STAGE/FoundationRuntime.xcframework" "$ROOT/Artifacts/FoundationRuntime.xcframework"
rm -r -- "$STAGE/FoundationRuntime.xcframework"
rmdir -- "$STAGE"
python3 - "$FOUNDATION" "$ROOT/Artifacts/FoundationRuntime.source.json" "$VERSION" "$COMMIT" <<'PY'
from pathlib import Path
import hashlib
import json
import subprocess
import sys
root, output, version, commit = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4]
names = subprocess.check_output(
    ["git", "-C", str(root), "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
).decode().split("\0")
digest = hashlib.sha256()
for name in sorted(set(names)):
    path = root / name
    if not name or not path.is_file() or path.suffix not in (".go", ".mod", ".sum", ".proto", ".md") and name != "VERSION" and name != "internal/history/recent.json":
        continue
    digest.update(name.encode() + b"\0" + path.read_bytes() + b"\0")
output.write_text(json.dumps({
    "version": version, "commit": commit, "source_sha256": digest.hexdigest(),
    "architectures": ["ios-arm64", "ios-arm64-simulator", "macos-arm64"],
    "development_only": True
}, indent=2) + "\n")
PY
printf 'Built source-bound development runtime: %s\n' "$ROOT/Artifacts/FoundationRuntime.xcframework"
