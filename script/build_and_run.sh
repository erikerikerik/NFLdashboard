#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
swift build --disable-sandbox -c release ${ARCH:+--arch "$ARCH"}
app="$PWD/outputs/Fieldline.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp .build/release/Fieldline "$app/Contents/MacOS/"
cp games.csv plays.json pressure.json "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
if [ -f Fieldline.icns ]; then cp Fieldline.icns "$app/Contents/Resources/"; fi
codesign --force --sign - "$app"
if [[ "${1:-}" != --build ]]; then
  pkill -x Fieldline || true
  open -n "$app"
fi
