#!/bin/bash
# Offline regression tests. The input must be a current development build.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
unset FLOW_RELEASE_TEAM FLOW_RELEASE_IDENTITY RUBYOPT RUBYLIB
cd "$(dirname "$0")/.."
prepare=./Scripts/prepare-homebrew.sh
app="${1:-$PWD/.build/FLOW.app}"
[[ -d "$app" && "$app" == /*/FLOW.app ]] || { echo "Supply the absolute path to an ad hoc FLOW.app" >&2; exit 2; }
details="$(codesign -dv --verbose=4 "$app" 2>&1)"
grep -Eq '^(Signature=adhoc|Authority=FLOW Local Signing)$' <<<"$details" || { echo "Use a local development build." >&2; exit 2; }
expect_failure() {
    local name=$1 reason=$2 output
    shift 2
    if output="$("$@" 2>&1)"; then
        echo "FAIL expected refusal for $name" >&2
        exit 1
    fi
    if ! grep -Fq "$reason" <<<"$output"; then
        echo "FAIL unexpected response for $name" >&2
        echo "$output" >&2
        exit 1
    fi
    echo "PASS $name"
}

mkdir -p .build/homebrew
workspace="$(mktemp -d "$PWD/.build/homebrew-tests.XXXXXX")"
trap 'rm -r "$workspace" </dev/null' EXIT
find .build/homebrew -print | sort >"$workspace/initial"
"$prepare" --dry-run "$app"
expect_failure "Unknown generation mode" 'Usage:' "$prepare" --publish "$app"
expect_failure "Missing release identity" FLOW_RELEASE_TEAM "$prepare" --package "$app"
expect_failure "Unsigned distribution attempt" 'Expected Developer ID Application' env \
    FLOW_RELEASE_TEAM=ABCDE12345 FLOW_RELEASE_IDENTITY=0000000000000000000000000000000000000000 "$prepare" --package "$app"

copy="$workspace/FLOW.app"
ditto "$app" "$copy"
plist="$copy/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string '1.0.0/other' "$plist"
expect_failure "Unsafe version" 'three-part numeric' "$prepare" --dry-run "$copy"
plutil -replace CFBundleShortVersionString -string '1.0.0' "$plist"
plutil -replace CFBundleIdentifier -string 'com.example.WrongApp' "$plist"
expect_failure "Wrong uninstall identity" 'bundle identifier' "$prepare" --dry-run "$copy"
plutil -replace CFBundleIdentifier -string local.flow.studio "$plist"
plutil -replace LSMinimumSystemVersion -string 16.0 "$plist"
expect_failure "Changed OS floor" 'macOS requirement' "$prepare" --dry-run "$copy"
ln -s Info.plist "$copy/Contents/unused"
expect_failure "Unexpected symlink" 'contains links' "$prepare" --dry-run "$copy"

find .build/homebrew -print | sort >"$workspace/final"
cmp "$workspace/initial" "$workspace/final"
echo "PASS no publishable files produced"
