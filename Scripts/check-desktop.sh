#!/bin/bash
# Opt in only. This puts a real dashboard in a full-screen Space on the current desktop.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  --full-screen) ;;
  *) echo "Usage: $0 --full-screen" >&2; exit 2 ;;
esac
d=.build/Desktop
mkdir -p "$d"
files=()
for file in Sources/Flow/*.swift; do
    if [[ "$file" != Sources/Flow/FlowApp.swift ]]; then files+=("$file"); fi
done
swiftc -swift-version 5 -package-name FLOW -emit-module -emit-object -whole-module-optimization \
  -module-name FlowCore Sources/FlowCore/*.swift -emit-module-path "$d/FlowCore.swiftmodule" -o "$d/FlowCore.o"
swiftc -swift-version 5 -package-name FLOW -parse-as-library -D DEBUG -j 4 -I "$d" \
  "$d/FlowCore.o" "${files[@]}" Scripts/CheckDesktop.swift -o "$d/FLOW-Desktop"
app="$PWD/$d/FLOW Desktop Check.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$d/FLOW-Desktop" "$app/Contents/MacOS/"
sed -e 's/local.flow.studio/local.flow.desktop-check/' -e 's|<string>Flow</string>|<string>FLOW-Desktop</string>|' \
    -e 's|<string>FLOW</string>|<string>FLOW Desktop Check</string>|g' Resources/Info.plist > "$app/Contents/Info.plist"
cp Design/Brand/FLOW{,-Menu,-Wordmark,-Icon}.png "$app/Contents/Resources/"
cp Design/Brand/FLOW.icns "$app/Contents/Resources/FlowRibbon.icns"
codesign --force --sign - "$app"
log="$PWD/$d/${1#--}.log"
: > "$log"
open -W -n --stdout "$log" --stderr "$log.err" "$app" --args "$1"
cat "$log"
grep -q '^PASS full screen ' "$log"
grep -q '^PASS restored ' "$log"
if grep -q '^FAIL ' "$log"; then exit 1; fi
