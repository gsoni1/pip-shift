#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/swiftpm build -c release -debug-info-format none "$@"
products=$(Scripts/swiftpm build -c release --show-bin-path "$@")
app="$PWD/dist/PiPShift.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" /usr/bin/swift Scripts/AppIcon.swift "$app/Contents/Resources/PiPShift.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$products/PiPShift" "$app/Contents/MacOS/PiPShift"
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"
echo "Built $app"
