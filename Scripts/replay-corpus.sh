#!/bin/bash
# Read pinned public gesture data only. No external code, audio, UI, or event taps.
set -euo pipefail
cd "$(dirname "$0")/.."
root=.build/TraceSearch
mkdir -p "$root"
swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/ReplayCorpus.swift -o "$root/replay"
python3 Scripts/TraceCorpus.py > "$root/inputs.txt" 2> "$root/skips.tsv" || { tail -15 "$root/skips.tsv" >&2; exit 1; }
"$root/replay" "$@" < "$root/inputs.txt" > "$root/results.tsv"
python3 Scripts/CheckCorpus.py "$@" | tee "$root/summary.log"
swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/ReplayHorizontal.swift -o "$root/replay-horizontal"
"$root/replay-horizontal" < "$root/inputs.txt" | tee "$root/horizontal.log"
