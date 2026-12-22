#!/bin/bash
# Read pinned recording data only. Build only the FlowCore sources from this project.
set -euo pipefail
cd "$(dirname "$0")/.."
commit=a53017dc289366031b6fc68ca8909b6fb500a177
mkdir -p .build
repo="${1:-.build/open-gestures-data}"
if [[ ! -d "$repo" ]]; then
    git clone --no-checkout --filter=blob:none https://github.com/01wil/OpenGestures.git "$repo"
fi
git -C "$repo" cat-file -e "$commit^{commit}"
cache=".build/recordings-$commit"
mkdir -p "$cache"
git -C "$repo" ls-tree --name-only "$commit:Tests/RecognizerTests/Fixtures" >"$cache/names"
while read -r name; do
    [[ "$name" == *.json ]] || continue
    git -C "$repo" show "$commit:Tests/RecognizerTests/Fixtures/$name" >"$cache/$name"
done < "$cache/names"
swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/ReplayRecordings.swift -o .build/ReplayRecordings
echo "OpenGestures $commit"
# Optional second argument is a read-only local profile file.
if [[ $# -ge 2 ]]; then
    .build/ReplayRecordings "$cache" "$2"
else
    .build/ReplayRecordings "$cache"
fi
