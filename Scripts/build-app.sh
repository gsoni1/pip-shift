#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

build_binary() {
    Scripts/swiftpm build -c release -debug-info-format none "$@" >&2 || return 1
    local products
    products=$(Scripts/swiftpm build -c release --show-bin-path "$@") || return 1
    echo "$products/PiPShift"
}

# Stage the public download separately so packaging cannot replace a running
# local copy with a different signature and invalidate its permissions.
mkdir -p .build dist
staging=""
if [[ "${1:-}" == "--release-zip" ]]; then
    shift
    staging=$(mktemp -d "$PWD/.build/release.XXXXXX")
    app="$staging/PiPShift.app"
    minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
    binaries=()
    for arch in arm64 x86_64; do
        slice=$(build_binary --triple "$arch-apple-macosx$minimum" \
            --scratch-path "$PWD/.build/release-$arch" "$@")
        binaries+=("$slice")
    done
    binary="$staging/PiPShift"
    xcrun lipo -create "${binaries[@]}" -output "$binary"
else
    app="$PWD/dist/PiPShift.app"
    binary=$(build_binary "$@")
fi

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" /usr/bin/swift Scripts/AppIcon.swift "$app/Contents/Resources/PiPShift.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$binary" "$app/Contents/MacOS/PiPShift"
signing=(--timestamp=none)
if [[ -n "$staging" && "${SIGN_IDENTITY:--}" != "-" ]]; then
    signing=(--options runtime --timestamp)
fi
codesign --force --sign "${SIGN_IDENTITY:--}" "${signing[@]}" "$app"
codesign --verify --strict --all-architectures --verbose=2 "$app"
echo "Built $app"

if [[ -n "$staging" ]]; then
    archive=PiPShift-macOS.zip
    ditto -c -k --norsrc --noextattr --keepParent "$app" "$staging/$archive"
    ditto -x -k "$staging/$archive" "$staging/check"
    unpacked="$staging/check/PiPShift.app"
    codesign --verify --strict --all-architectures "$unpacked"
    for arch in arm64 x86_64; do
        xcrun lipo "$unpacked/Contents/MacOS/PiPShift" -verify_arch "$arch"
    done
    cmp "$app/Contents/MacOS/PiPShift" "$unpacked/Contents/MacOS/PiPShift"
    mv "$staging/$archive" "dist/$archive"
    echo "Verified dist/$archive"
    (cd dist && shasum -a 256 "$archive")
fi
