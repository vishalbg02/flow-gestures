#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Flow
bin="$(swift build -c release --show-bin-path)"
app="$PWD/.build/FLOW.app"
mkdir -p "$app/Contents/"{MacOS,Helpers,Resources}
cp Resources/Info.plist "$app/Contents/"
cp "$bin/Flow" "$app/Contents/MacOS/Flow"
xcrun clang -O2 -mmacosx-version-min=15.0 TrackpadLab/Sources/ContactSource.c -framework CoreFoundation -o "$app/Contents/Helpers/ContactSource"
cp Design/Brand/FLOW.icns "$app/Contents/Resources/FlowRibbon.icns"
rm -f "$app/Contents/Resources/Flow.icns"
cp Design/Brand/FLOW{,-Menu,-Wordmark,-Icon}.png "$app/Contents/Resources/"
codesign --force --options runtime -s - "$app/Contents/Helpers/ContactSource"
codesign --force --options runtime -s - "$app"
codesign --verify --strict --deep "$app"
echo "$app"
