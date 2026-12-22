#!/bin/bash
# Exercise the real staging path with fake public signer metadata. No signing identities are loaded.
set -euo pipefail
cd "$(dirname "$0")/.."
prepare=./Scripts/prepare-release.sh
expect_failure() {
    local label=$1 message=$2 output
    shift 2
    if output="$("$@" 2>&1)"; then
        echo "FAIL expected refusal for $label" >&2
        exit 1
    fi
    if ! grep -Fq "$message" <<<"$output"; then
        echo "FAIL unexpected response for $label" >&2
        echo "$output" >&2
        exit 1
    fi
    echo "PASS $label"
}

unset FLOW_RELEASE_TEAM FLOW_RELEASE_IDENTITY
expect_failure "Missing team" FLOW_RELEASE_TEAM "$prepare" --stage
export FLOW_RELEASE_TEAM=ABCDE12345
expect_failure "Missing fingerprint" FLOW_RELEASE_IDENTITY "$prepare" --stage
export FLOW_RELEASE_IDENTITY=-
expect_failure "Ad hoc identity" FLOW_RELEASE_IDENTITY "$prepare" --stage
export FLOW_RELEASE_IDENTITY=0000000000000000000000000000000000000000
expect_failure "Invalid team" FLOW_RELEASE_TEAM env FLOW_RELEASE_TEAM=abcde12345 "$prepare" --stage
expect_failure "Incomplete app" 'physical app bundle' "$prepare" --verify "$PWD/.build/missing/FLOW.app"

run="$("$prepare" --stage)"
app="$(tail -1 <<<"$run")"
[[ "$app" == "$PWD"/.build/releases/prepare.*/FLOW.app ]]
stage="$(dirname "$app")"
grep -Fxq "FLOW_RELEASE_TEAM=$FLOW_RELEASE_TEAM" "$stage/ExpectedSigner.txt"
grep -Fxq "FLOW_RELEASE_IDENTITY=$FLOW_RELEASE_IDENTITY" "$stage/ExpectedSigner.txt"
(cd "$stage/source" && shasum -a 256 -c ../Sources.sha256 >/dev/null)
(cd "$stage" && shasum -a 256 -c BeforeSigning.sha256 >/dev/null)
echo "PASS isolated staging and metadata"
expect_failure "Ad hoc signing check" 'Expected Developer ID Application' "$prepare" --check-signed "$app"
expect_failure "Ad hoc distribution check" 'Expected Developer ID Application' "$prepare" --verify "$app"
expect_failure "Existing preflight" 'RELEASE BLOCKED' ./Scripts/release-preflight.sh "$app"

# Modify only a disposable copy of this test's private build.
scratch="$(mktemp -d "$stage/rejection.XXXXXX")"
trap 'rm -r "$scratch"' EXIT
ditto "$app" "$scratch/FLOW.app"
ln -s Info.plist "$scratch/FLOW.app/Contents/unexpected"
expect_failure "Unexpected symlink" 'physical app bundle' "$prepare" --verify "$scratch/FLOW.app"
rm "$scratch/FLOW.app/Contents/unexpected"
printf 'broken' >"$scratch/FLOW.app/Contents/Helpers/ContactSource"
expect_failure "Replaced helper" 'Invalid helper signature' "$prepare" --verify "$scratch/FLOW.app"
echo "PASS offline staging suite"
echo "Test stage $stage"
