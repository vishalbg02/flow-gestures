#!/bin/bash
# Recompile this lab with a read-only startup check. No prompt, tap or contact stream.
set -euo pipefail
cd "$(dirname "$0")/.."
original=".build/FLOW Trackpad Lab.app"
tmp="$(mktemp -d "$PWD/.build/rebuild.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
app="$tmp/FLOW Trackpad Lab.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers"
cp Info.plist "$app/Contents/"
cp "$original/Contents/Helpers/ContactSource" "$app/Contents/Helpers/"
cp Sources/*.swift "$tmp/"
python3 - "$tmp/Lab.swift" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
needle="    static func main() {"
assert s.count(needle)==1
p.write_text(s.replace(needle,needle+'''
        if CommandLine.arguments.contains("--access-status-only") {
            print(AXIsProcessTrusted() ? "authorized":"unavailable")
            return
        }'''))
PY
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
xcrun swiftc -swift-version 5 -O "$tmp"/*.swift -o "$app/Contents/MacOS/TrackpadLab"
python3 sign-local.py "$app"
codesign --verify --strict --deep "$app"
requirement(){ codesign -dr - "$1" 2>&1 | grep '^designated =>'; }
hash(){ codesign -dvvv "$1" 2>&1 | grep '^CDHash='; }
[[ "$(requirement "$app")" == "$(requirement "$original")" ]]
[[ "$(hash "$app")" != "$(hash "$original")" ]]
requirement "$app"
hash "$original"
hash "$app"
open -W -n -g --stdout "$tmp/status" "$app" --args --access-status-only
cat "$tmp/status"
grep -qx authorized "$tmp/status"
echo "PASS macOS recognizes existing lab approval on a different signed build"
