#!/bin/bash
# Exercise notarize-release.sh with fake Apple tools. No network, keychain or certificate is used.
set -euo pipefail
export LC_ALL=C
unset FLOW_RELEASE_TEAM FLOW_RELEASE_IDENTITY
cd "$(dirname "$0")/.."
real="$PWD/Scripts/notarize-release.sh"
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/repo/Scripts" "$work/bin"

# The release script resets PATH on purpose. Only this disposable copy sees the stubs.
sed "s|^export PATH=|&$work/bin:|" "$real" >"$work/repo/Scripts/notarize-release.sh"
[[ $(diff "$real" "$work/repo/Scripts/notarize-release.sh" | grep -c '^>') == 1 ]]
cat >"$work/repo/Scripts/prepare-release.sh" <<'STUB'
#!/bin/bash
echo "prepare $1" >>"$FAKE/calls"
[[ ! -e "$FAKE/fail${1}" ]]
STUB
cat >"$work/bin/xcrun" <<'STUB'
#!/bin/bash
if [[ $1 == --find ]]; then [[ ! -e "$FAKE/missing-$2" ]]; exit; fi
echo "$1 $2" >>"$FAKE/calls"
case "$1 $2" in
    "notarytool submit")
        [[ -f $3 ]] || exit 64
        printf '%s\n' "${@:4}" >"$FAKE/arguments"
        if [[ -e "$FAKE/change-app" ]]; then echo changed >>"$APP/Contents/MacOS/Flow"; fi
        cat "$FAKE/result.json"
        exit "$(cat "$FAKE/submit-exit")" ;;
    "notarytool log") echo '{"issues":"example issue"}' >"${@: -1}" ;;
    "stapler staple") [[ ! -e "$FAKE/fail-staple" ]] || exit 65; echo ticket >"$3/Contents/CodeResources" ;;
    "stapler validate") [[ ! -e "$FAKE/fail-validate" && -f "$3/Contents/CodeResources" ]] ;;
    *) exit 64 ;;
esac
STUB
cat >"$work/bin/spctl" <<'STUB'
#!/bin/bash
echo spctl >>"$FAKE/calls"
printf '%s: accepted\nsource=%s\n' "$APP" "$(cat "$FAKE/source")" >&2
[[ ! -e "$FAKE/fail-spctl" ]]
STUB
chmod +x "$work/repo/Scripts/"*.sh "$work/bin/"*
export FAKE="$work/fake" APP="$work/build/FLOW.app"
notarize="$work/repo/Scripts/notarize-release.sh"
id=11111111-2222-3333-4444-555555555555

reset() {
    rm -rf "$FAKE" "$work/build" "$work/repo/.build"
    mkdir -p "$FAKE" "$APP/Contents/MacOS"
    echo binary >"$APP/Contents/MacOS/Flow"
    echo "{\"id\":\"$id\",\"status\":\"Accepted\"}" >"$FAKE/result.json"
    echo 0 >"$FAKE/submit-exit"
    echo 'Notarized Developer ID' >"$FAKE/source"
    : >"$FAKE/calls"
}
expect_failure() {
    local label=$1 message=$2 output
    shift 2
    if output="$("$@" 2>&1)"; then echo "FAIL expected refusal for $label" >&2; exit 1; fi
    if ! grep -Fq -- "$message" <<<"$output"; then
        printf 'FAIL unexpected response for %s\n%s\n' "$label" "$output" >&2
        exit 1
    fi
    echo "PASS $label"
}
never() { if grep -Fq -- "$1" "$FAKE/calls"; then echo "FAIL unexpected $1" >&2; exit 1; fi; }

reset
expect_failure "Missing arguments" 'Usage:' "$notarize"
expect_failure "Missing profile" 'Usage:' "$notarize" "$APP"
expect_failure "Credential option" 'Usage:' "$notarize" --password secret "$APP"
expect_failure "Profile with an address" 'profile name' "$notarize" --profile me@example.org "$APP"
expect_failure "Pasted app password" 'app-specific password' "$notarize" --profile abcd-efgh-ijkl-mnop "$APP"
# Read the whole output first. A pipe that grep closes early can hide a match.
"$notarize" --profile abcd-efgh-ijkl-mnop "$APP" >"$work/output" 2>&1 || true
if grep -q abcd-efgh "$work/output"; then echo "FAIL repeated a password" >&2; exit 1; fi
expect_failure "Relative path" 'absolute path' "$notarize" --profile flow build/FLOW.app
expect_failure "Missing app" 'No app bundle' "$notarize" --profile flow "$work/none/FLOW.app"
for tool in notarytool stapler; do
    touch "$FAKE/missing-$tool"
    expect_failure "Missing $tool" "Missing $tool" "$notarize" --profile flow "$APP"
    rm "$FAKE/missing-$tool"
done
touch "$FAKE/fail--check-signed"
expect_failure "Unsigned app" 'Sign and check' "$notarize" --profile flow "$APP"
never notarytool

reset
"$notarize" --dry-run --profile flow "$APP" >"$work/output"
grep -Fq 'nothing was sent to Apple' "$work/output"
never notarytool; never stapler; never spctl
[[ -z "$(ls "$work/repo/.build/notarize")" ]]
echo "PASS dry run submits nothing"

reset
"$notarize" --profile flow "$APP" >"$work/output"
grep -Fq "Notarized and stapled $APP" "$work/output"
printf '%s\n' 'prepare --check-signed' 'notarytool submit' 'notarytool log' 'stapler staple' 'stapler validate' \
    spctl 'prepare --verify' | cmp - "$FAKE/calls"
printf '%s\n' --keychain-profile flow --wait --timeout 1h --output-format json | cmp - "$FAKE/arguments"
ls "$work"/repo/.build/notarize/submit.*/{FLOW.zip,FLOW.zip.sha256,Submitted.sha256,Stapled.sha256,result.json,notary-log.json} >/dev/null
echo "PASS accepted build is stapled and checked in order"

reset
echo "{\"id\":\"$id\",\"status\":\"Invalid\"}" >"$FAKE/result.json"
expect_failure "Rejected with exit 0" 'Status Invalid' "$notarize" --profile flow "$APP"
never 'stapler staple'
expect_failure "Rejection shows Apple's log" 'example issue' "$notarize" --profile flow "$APP"
echo "{\"id\":\"$id\",\"status\":\"In Progress\"}" >"$FAKE/result.json"
echo 1 >"$FAKE/submit-exit"
expect_failure "Timed out submission" "notarytool info $id" "$notarize" --profile flow "$APP"
: >"$FAKE/result.json"
expect_failure "Unknown profile or no network" 'Status unknown' "$notarize" --profile flow "$APP"
never 'stapler staple'
reset
echo 1 >"$FAKE/submit-exit"
expect_failure "Accepted text with failed exit" 'exit 1' "$notarize" --profile flow "$APP"
never 'stapler staple'
reset
touch "$FAKE/change-app"
expect_failure "App changed during review" 'app changed' "$notarize" --profile flow "$APP"
never 'stapler staple'
for case in 'fail-staple|stapling failed' 'fail-validate|did not validate' 'fail-spctl|Gatekeeper rejected' 'fail--verify|Final release checks'; do
    reset
    touch "$FAKE/${case%%|*}"
    expect_failure "${case%%|*}" "${case#*|}" "$notarize" --profile flow "$APP"
done
reset
echo 'Developer ID' >"$FAKE/source"
expect_failure "Not notarized for Gatekeeper" 'did not report' "$notarize" --profile flow "$APP"
echo "PASS notarization suite"
