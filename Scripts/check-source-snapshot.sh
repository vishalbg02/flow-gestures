#!/bin/bash
# Compare local candidate files with an independent rebuild at reviewed HEAD.
# Never execute the supplied formula or read archive members from the candidate.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
fail() { echo "FLOW snapshot: $*" >&2; exit 1; }
if [[ $# != 1 || ! -d $1 || -L $1 ]]; then
    echo "Usage: $0 <source snapshot directory>" >&2
    exit 2
fi
candidate=$(cd "$1" && pwd -P)
cd "$(dirname "$0")/.."
expected=$(./Scripts/prepare-source-release.sh --draft)
[[ $expected == "$PWD"/.build/source.?????? ]] || fail "Invalid rebuild location."
trap 'rm -rf "$expected"' EXIT

# Only the four files and one Formula directory are part of the distribution.
# Globs include dotfiles, and the Formula directory is checked before traversal.
shopt -s dotglob nullglob
members=("$candidate"/*)
[[ ${#members[@]} == 4 ]] || fail "Unexpected snapshot contents."
[[ -d "$candidate/Formula" && ! -L "$candidate/Formula" ]] || fail "Invalid Formula directory."
formula=("$candidate"/Formula/*)
[[ ${#formula[@]} == 1 ]] || fail "Unexpected formula contents."
for file in "$expected"/{REVISION,SHA256SUMS,*.tar.gz,Formula/flow-macos-source.rb}; do
    name=${file#"$expected/"}
    target="$candidate/$name"
    [[ -f "$target" && ! -L "$target" ]] || fail "Missing or linked $name."
    cmp -s "$file" "$target" || fail "Changed $name."
done
echo "PASS snapshot, revision, checksum and formula match the reviewed checkout"
