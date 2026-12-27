#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
codesign --verify --strict dist/PiPShift.app
staging=$(mktemp -d "$PWD/.build/archive.XXXXXX")
mkdir -p "$staging/PiPShift"
cp -R dist/PiPShift.app README.md Package.swift Sources Tests Resources Scripts Examples .gitignore "$staging/PiPShift/"
ditto -c -k --norsrc --noextattr --keepParent "$staging/PiPShift" dist/PiPShift.zip
ditto -x -k dist/PiPShift.zip "$staging/expanded"
codesign --verify --strict --verbose=2 "$staging/expanded/PiPShift/PiPShift.app"
cmp dist/PiPShift.app/Contents/MacOS/PiPShift "$staging/expanded/PiPShift/PiPShift.app/Contents/MacOS/PiPShift"
echo "Verified dist/PiPShift.zip"
