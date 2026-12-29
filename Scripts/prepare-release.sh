#!/bin/bash
# Offline preparation only. The normal development app and installed copy stay intact.
set -euo pipefail
export LC_ALL=C
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

fail() { echo "BLOCK $*" >&2; exit 1; }
usage() {
    echo "Usage: $0 --dry-run | --stage | --check-signed /path/to/FLOW.app | --verify /path/to/FLOW.app" >&2
    echo "Except for --dry-run, set FLOW_RELEASE_TEAM and FLOW_RELEASE_IDENTITY (40-digit certificate fingerprint)." >&2
    exit 2
}
case "${1:-}" in
    --dry-run|--stage) [[ $# == 1 ]] || usage ;;
    --check-signed|--verify) [[ $# == 2 ]] || usage ;;
    *) usage ;;
esac
mode=$1
if [[ "$mode" != --dry-run ]]; then
    team="${FLOW_RELEASE_TEAM:-}"
    identity="${FLOW_RELEASE_IDENTITY:-}"
    [[ $team =~ ^[A-Z0-9]{10}$ ]] || fail "Set FLOW_RELEASE_TEAM to a 10-character Developer ID team."
    [[ $identity =~ ^[A-Fa-f0-9]{40}$ ]] || fail "Set FLOW_RELEASE_IDENTITY to the exact certificate fingerprint."
    identity="$(printf %s "$identity" | tr '[:lower:]' '[:upper:]')"
fi

check_payload() {
    local app=$1 file
    [[ -d "$app" && ! -L "$app" && -z "$(find "$app" -type l -print -quit)" ]] || fail "Expected a physical app bundle without symbolic links."
    [[ -x "$app/Contents/MacOS/Flow" && -x "$app/Contents/Helpers/ContactSource" ]] || fail "Missing executable or helper."
    cmp "$root/Resources/Info.plist" "$app/Contents/Info.plist" || fail "Info.plist differs from the release source."
    cmp "$root/Design/Brand/FLOW.icns" "$app/Contents/Resources/FlowRibbon.icns" || fail "Unexpected app icon."
    for file in FLOW{,-Menu,-Wordmark,-Icon}.png; do
        cmp "$root/Design/Brand/$file" "$app/Contents/Resources/$file" || fail "Unexpected artwork in $file."
    done
    codesign --verify --strict --all-architectures "$app/Contents/Helpers/ContactSource" || fail "Invalid helper signature."
    codesign --verify --deep --strict --all-architectures "$app"
}

if [[ "$mode" == --check-signed || "$mode" == --verify ]]; then
    [[ $2 == /*/FLOW.app ]] || fail "Use the absolute path to FLOW.app."
    check_payload "$2"
    # Match the exact leaf on both code objects. The team alone can have multiple certificates.
    rule="anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"$team\" and certificate leaf = H\"$identity\""
    for code in "$2/Contents/Helpers/ContactSource" "$2"; do
        codesign --verify --strict --all-architectures -R="$rule" "$code" || fail "Expected Developer ID Application team and certificate for $(basename "$code")."
        details="$(codesign -dv --verbose=4 "$code" 2>&1)"
        grep -Eq '^CodeDirectory .*flags=.*runtime' <<<"$details" || fail "Hardened runtime missing."
        grep -Eq '^Timestamp=' <<<"$details" || fail "Secure timestamp missing."
    done
    if [[ "$mode" == --verify ]]; then
        exec "$root/Scripts/release-preflight.sh" "$2"
    fi
    echo "Signing identity matched. Distribution still requires notarization and release checks."
    exit 0
fi

# Snapshot only the first-party inputs needed by build.sh. The isolated project
# gets a fresh SwiftPM scratch directory and a fresh, empty bundle.
mkdir -p .build/releases
stage="$(mktemp -d "$root/.build/releases/prepare.XXXXXX")"
src="$stage/source"
mkdir -p "$src"/{Scripts,Resources,Design/Brand,TrackpadLab/Sources}
cp Package.swift LICENSE NOTICE.md "$src/"
cp Scripts/build.sh "$src/Scripts/"
cp Resources/Info.plist "$src/Resources/"
cp Design/Brand/FLOW{,-Menu,-Wordmark,-Icon}.png Design/Brand/FLOW.icns "$src/Design/Brand/"
cp TrackpadLab/Sources/{Pointer.swift,ContactSource.c} "$src/TrackpadLab/Sources/"
cp -R Sources Tests "$src/"
[[ -z "$(find "$src" -type l ! -path "$src/Sources/Flow/Pointer.swift" -print -quit)" ]] || fail "Unexpected link in the build inputs."
[[ "$(readlink "$src/Sources/Flow/Pointer.swift")" == ../../TrackpadLab/Sources/Pointer.swift ]] || fail "Unexpected pointer implementation."
(
    cd "$src"
    find . -type f -print0 | sort -z | xargs -0 shasum -a 256
) >"$stage/Sources.sha256"
echo "Stage $stage"
FLOW_SIGN_IDENTITY=- "$src/Scripts/build.sh" >"$stage/build.log" 2>&1 || { tail -20 "$stage/build.log" >&2; fail "Isolated build failed."; }
mv "$src/.build/FLOW.app" "$stage/FLOW.app"
app="$stage/FLOW.app"
check_payload "$app"
for code in "$app/Contents/Helpers/ContactSource" "$app"; do
    details="$(codesign -dv --verbose=4 "$code" 2>&1)"
    grep -Eq '^Signature=adhoc$' <<<"$details" || fail "Expected an ad hoc staging signature."
    grep -Eq '^CodeDirectory .*flags=.*runtime' <<<"$details" || fail "Hardened runtime missing."
done
# Keep the tiny source snapshot and evidence. Only clean up the scratch tree we created.
rm -r "$src/.build" </dev/null
(
    cd "$stage"
    find FLOW.app -type f -print0 | sort -z | xargs -0 shasum -a 256
) >"$stage/BeforeSigning.sha256"
if [[ "$mode" == --stage ]]; then
    printf 'FLOW_RELEASE_TEAM=%s\nFLOW_RELEASE_IDENTITY=%s\n' "$team" "$identity" >"$stage/ExpectedSigner.txt"
    echo "Prepared for separate signing. No credential was accessed."
fi
echo "Local staging only. Ad hoc signatures cannot pass distribution checks."
echo "$app"
