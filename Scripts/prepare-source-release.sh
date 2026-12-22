#!/bin/bash
# Prepare a local source snapshot. Never install, upload, sign or publish.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
umask 077
cd "$(dirname "$0")/.."
fail() { echo "FLOW source: $*" >&2; exit 1; }
if [[ $# != 1 || ( $1 != --draft && $1 != --stage ) ]]; then
    echo "Usage: $0 --draft | --stage" >&2
    exit 2
fi

revision=$(git rev-parse --verify 'HEAD^{commit}')
[[ "$(git rev-parse --show-toplevel)" == "$PWD" ]] || fail "Run from a FLOW checkout."
[[ ! -L .build ]] || fail "Refusing a linked build directory."
mkdir -p .build
out=$(mktemp -d "$PWD/.build/source.XXXXXX")
cleanup() { rm -rf "$out"; }
trap cleanup EXIT

# Use the committed tree throughout, including the version. Never copy a worktree.
git ls-tree -rz "$revision" > "$out/tree"
paths=()
pointer=Sources/Flow/Pointer.swift
target=../../TrackpadLab/Sources/Pointer.swift
license=false
while IFS= read -r -d '' entry; do
    file=${entry#*$'\t'}
    mode=${entry%% *}
    case "$file" in
        "$pointer")
            [[ "$mode" == 120000 && "$(git rev-parse "$revision:$file")" == "$(printf %s "$target" | git hash-object --stdin)" ]] ||
                fail "Unexpected pointer implementation link."
            continue ;;
        Package.swift|Scripts/build.sh|Resources/Info.plist|TrackpadLab/Sources/ContactSource.c|TrackpadLab/Sources/Pointer.swift) ;;
        Design/Brand/FLOW.icns) ;;
        Design/Brand/FLOW.png|Design/Brand/FLOW-Icon.png|Design/Brand/FLOW-Menu.png|Design/Brand/FLOW-Wordmark.png) ;;
        Design/Brand/FLOW.svg|Design/Brand/FLOW-Icon.svg|Design/Brand/FLOW-Menu.svg|Design/Brand/FLOW-Wordmark.svg) ;;
        Documentation/Planning/Source-Release.md|NOTICE|NOTICE.md|NOTICE.txt) ;;
        LICENSE|LICENSE.md|LICENSE.txt|COPYING|COPYING.md|COPYING.txt)
            if [[ $(git cat-file -s "$revision:$file") -gt 0 ]]; then license=true; fi ;;
        Sources/*|Tests/*)
            [[ "$file" =~ ^(Sources/(Flow|FlowCore)|Tests/(FlowCoreTests|FlowLayoutTests))/[A-Za-z0-9_-]+\.swift$ ]] ||
                fail "Review unexpected tracked path in Sources or Tests."
            ;;
        *) continue ;;
    esac
    [[ "$mode" == 100644 || "$mode" == 100755 ]] || fail "Expected only regular files."
    paths+=("$file")
done < "$out/tree"
rm "$out/tree"
if ! "$license"; then
    [[ "$1" == --draft ]] || fail "No committed root license. Use --draft for local testing."
    echo "Private rehearsal only. No root license detected." >&2
fi
git show "$revision:Resources/Info.plist" > "$out/plist"
version=$(plutil -extract CFBundleShortVersionString raw "$out/plist")
rm "$out/plist"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid version."
name="FLOW-$version-source-${revision:0:12}"
git -c core.attributesFile=/dev/null -c tar.umask=0022 archive --format=tar \
    --prefix="$name/" --output="$out/source.tar" "$revision" -- "$pointer" "${paths[@]}"
[[ "$(git get-tar-commit-id < "$out/source.tar")" == "$revision" ]] || fail "Wrong commit."

# Compare unpacked bytes to Git blobs. Detect omitted files and attribute filters.
tar -xf "$out/source.tar" -C "$out"
(
    cd "$out/$name"
    [[ -x Scripts/build.sh && -f Package.swift && -f TrackpadLab/Sources/ContactSource.c &&
       -f Resources/Info.plist && -f Design/Brand/FLOW.icns ]] || fail "Missing build inputs."
    [[ -L "$pointer" && "$(readlink "$pointer")" == "$target" && -f "$pointer" ]] ||
        fail "Missing shared pointer source."
    rm "$pointer"
    [[ $(find . -type f | wc -l) -eq ${#paths[@]} ]] || fail "Unexpected archive members."
    [[ -z "$(find . ! -type f ! -type d -print)" ]] || fail "Unsafe archive members."
    git hash-object --no-filters -- "${paths[@]}" > "$out/actual"
)
printf '%s\n' "${paths[@]/#/$revision:}" | git cat-file --batch-check='%(objectname)' > "$out/expected"
cmp "$out/actual" "$out/expected" || fail "Archive differs from Git."
rm -rf "$out/$name"
rm "$out/actual" "$out/expected"
(
    cd "$out"
    gzip -n -9 < source.tar > "$name.tar.gz"
    rm source.tar
    shasum -a 256 "$name.tar.gz" > SHA256SUMS
    printf '%s\n' "$revision" > REVISION
)
mkdir "$out/Formula"
template=Packaging/Homebrew/flow-macos-source.rb.in
[[ $(git ls-tree "$revision" -- "$template" | cut -d' ' -f1) == 100644 ]] || fail "Missing formula template."
git show "$revision:$template" > "$out/template"
sha=$(awk '{print $1}' "$out/SHA256SUMS")
[[ "$sha" =~ ^[0-9a-f]{64}$ ]] || fail "Invalid archive checksum."
sed -e "s/@VERSION@/$version/g" -e "s/@SHA256@/$sha/g" -e "s/@ARCHIVE@/$name.tar.gz/g" \
    "$out/template" > "$out/Formula/flow-macos-source.rb"
rm "$out/template"
ruby -c "$out/Formula/flow-macos-source.rb" >&2
trap - EXIT
echo "Local $1 for $revision. Review licensing and contents before public distribution." >&2
printf '%s\n' "$out"
