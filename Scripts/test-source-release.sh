#!/bin/bash
# Exercise the committed, source-only distribution in an isolated workspace.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
unset FLOW_RENDER_DIR FLOW_RELEASE_TEAM FLOW_RELEASE_IDENTITY GZIP HOMEBREW_NO_INSTALL_FROM_API FLOW_SOURCE_FIXTURE
cd "$(dirname "$0")/.."
prepare=./Scripts/prepare-source-release.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/flow-source-tests.XXXXXX")
first= second=
cleanup() {
    rm -rf "$work"
    for output in "$first" "$second"; do
        if [[ $output == "$PWD"/.build/source.?????? ]]; then rm -rf "$output"; fi
    done
}
trap cleanup EXIT

if "$prepare" --publish >"$work/unexpected" 2>&1; then exit 1; fi
grep -q 'Usage:' "$work/unexpected"
echo "PASS unsupported publication request rejected"
if [[ -z "$(git ls-tree --name-only HEAD | grep -E '^(LICENSE|COPYING)(\.(md|txt))?$' || true)" ]]; then
    if "$prepare" --stage >"$work/stage" 2>&1; then exit 1; fi
    grep -q 'No committed root license' "$work/stage"
    echo "PASS unlicensed staging refused"
fi
first=$("$prepare" --draft)
second=$("$prepare" --draft)
test "$(cat "$first/REVISION")" = "$(git rev-parse HEAD)"
cmp "$first/REVISION" "$second/REVISION"
cmp "$first/SHA256SUMS" "$second/SHA256SUMS"
cmp "$first"/*.tar.gz "$second"/*.tar.gz
cmp "$first/Formula/flow-macos-source.rb" "$second/Formula/flow-macos-source.rb"
root="$PWD"
echo "PASS repeat archives are byte-identical"
(cd "$first" && shasum -a 256 -c SHA256SUMS)
gzip -dc "$first"/*.tar.gz >"$work/source.tar"
test "$(git get-tar-commit-id < "$work/source.tar")" = "$(cat "$first/REVISION")"
tar -xf "$work/source.tar" -C "$work"
source_dir=("$work"/FLOW-*-source-*)
test "${#source_dir[@]}" = 1
(
    cd "${source_dir[0]}"
    test "$(readlink Sources/Flow/Pointer.swift)" = ../../TrackpadLab/Sources/Pointer.swift
    find . -type f >"$work/files"
    if grep -Eq '/([.]build|[.]git|Evidence|Practice)/|[.](log|json|dmg|zip|p12|key|mobileprovision)$' "$work/files"; then
        echo "FAIL unexpected private or binary release input" >&2
        exit 1
    fi
    echo "PASS source inventory and shared pointer link"
    if ! swift test >"$work/tests.log" 2>&1; then
        tail -25 "$work/tests.log" >&2
        exit 1
    fi
    echo "PASS $(grep -c 'Test Case .* passed ' "$work/tests.log") XCTest cases from unpacked source"
    if ! ./Scripts/build.sh >"$work/build.log" 2>&1; then
        tail -25 "$work/build.log" >&2
        exit 1
    fi
    app=.build/FLOW.app
    codesign --verify --strict --deep "$app"
    test -x "$app/Contents/Helpers/ContactSource"
    cmp Resources/Info.plist "$app/Contents/Info.plist"
    cmp Design/Brand/FLOW.icns "$app/Contents/Resources/FlowRibbon.icns"
    echo "PASS packaged local build, icon, metadata and helper"
)
if [[ -x /opt/homebrew/bin/brew ]]; then
    (cd "$first" && HOMEBREW_DEVELOPER=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 \
        /opt/homebrew/bin/brew ruby "$root/Packaging/Homebrew/check-source.rb")
    ./Scripts/test-source-tap.sh
else
    echo "SKIP Homebrew unavailable"
fi
