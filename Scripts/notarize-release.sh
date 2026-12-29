#!/bin/bash
# Submit a signed FLOW.app to Apple, then staple and check the ticket.
# Takes the NAME of a notarytool keychain profile. Never pass a credential here.
set -euo pipefail
export LC_ALL=C
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

fail() { echo "BLOCK $*" >&2; exit 1; }
usage() {
    echo "Usage: $0 [--dry-run] --profile NAME /absolute/path/to/FLOW.app" >&2
    echo "Set FLOW_RELEASE_TEAM and FLOW_RELEASE_IDENTITY as for prepare-release.sh." >&2
    echo "Save the profile first with xcrun notarytool store-credentials NAME." >&2
    exit 2
}
dry=false
if [[ "${1:-}" == --dry-run ]]; then dry=true; shift; fi
[[ $# == 3 && $1 == --profile ]] || usage
profile=$2
app=$3
# Do not repeat the value. It could be a password pasted by mistake.
[[ $profile =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || fail "Use a profile name of letters, digits, dots, dashes or underscores."
[[ ! $profile =~ ^[a-z]{4}-[a-z]{4}-[a-z]{4}-[a-z]{4}$ ]] || fail "That looks like an app-specific password. Pass a keychain profile name."
[[ "$app" == /*/FLOW.app ]] || fail "Use the absolute path to FLOW.app."
[[ -d "$app" && ! -L "$app" ]] || fail "No app bundle at $app"
for tool in notarytool stapler; do
    xcrun --find "$tool" >/dev/null 2>&1 || fail "Missing $tool. Select a full Xcode with xcode-select."
done
command -v spctl >/dev/null || fail "Missing spctl."

# Team, certificate, hardened runtime, timestamps and payload must already match.
"$root/Scripts/prepare-release.sh" --check-signed "$app" || fail "Sign and check the app before notarization."

mkdir -p "$root/.build/notarize"
work="$(mktemp -d "$root/.build/notarize/submit.XXXXXX")"
archive="$work/FLOW.zip"
ditto -c -k --keepParent "$app" "$archive"
manifest() { (cd "$app" && find . -type f -print0 | sort -z | xargs -0 shasum -a 256); }
manifest >"$work/Submitted.sha256"
(cd "$work" && shasum -a 256 FLOW.zip >FLOW.zip.sha256)

if "$dry"; then
    rm -r "$work"
    echo "Dry run. Local checks passed and nothing was sent to Apple. The keychain profile was not read."
    echo "Would submit $app with profile $profile and wait for the result"
    echo "Would staple the ticket and validate it with stapler, spctl and release-preflight.sh"
    exit 0
fi

echo "Submitting to Apple. Records stay in $work"
code=0
xcrun notarytool submit "$archive" --keychain-profile "$profile" --wait --timeout 1h \
    --output-format json >"$work/result.json" 2>"$work/submit.log" || code=$?
field() { plutil -extract "$1" raw -o - "$work/result.json" 2>/dev/null || true; }
id="$(field id)"
status="$(field status)"
[[ $id =~ ^[A-Fa-f0-9-]{36}$ ]] || id=
# notarytool can exit with 0 for a rejected archive. Only Accepted counts.
if [[ $code != 0 || "$status" != Accepted || -z "$id" ]]; then
    tail -20 "$work/submit.log" >&2
    if [[ -n "$id" ]]; then
        xcrun notarytool log "$id" --keychain-profile "$profile" "$work/notary-log.json" >/dev/null 2>&1 || true
        if [[ -s "$work/notary-log.json" ]]; then cat "$work/notary-log.json" >&2; fi
        echo "Submission $id. Check it later with xcrun notarytool info $id --keychain-profile $profile" >&2
    fi
    fail "Notarization not accepted. Status ${status:-unknown}, exit $code. The app was not stapled."
fi
echo "Accepted $id"
# The log can carry warnings for an accepted build. Keep it with the release record.
xcrun notarytool log "$id" --keychain-profile "$profile" "$work/notary-log.json" >/dev/null 2>&1 ||
    echo "Could not save the notary log. Fetch it later with submission $id." >&2

manifest | cmp - "$work/Submitted.sha256" || fail "The app changed while Apple checked it. Do not staple or distribute it."
xcrun stapler staple "$app" || fail "Accepted, but stapling failed. Retry with xcrun stapler staple."
xcrun stapler validate "$app" || fail "The stapled ticket did not validate."
assessment="$(spctl --assess --type execute --verbose=4 "$app" 2>&1)" || { echo "$assessment" >&2; fail "Gatekeeper rejected the app."; }
echo "$assessment"
grep -Fxq 'source=Notarized Developer ID' <<<"$assessment" || fail "Gatekeeper did not report a notarized Developer ID."
"$root/Scripts/prepare-release.sh" --verify "$app" || fail "Final release checks failed."
manifest >"$work/Stapled.sha256"
echo "Notarized and stapled $app"
echo "Records $work"
