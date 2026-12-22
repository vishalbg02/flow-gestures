#!/bin/bash
# Offline only. Reuse the normalized fixtures from replay-corpus.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
cache=.build/TraceSearch
out=.build/RouteQA
if [ ! -s "$cache/inputs.txt" ] || [ ! -s "$cache/composed.txt" ]; then
  echo 'Missing cached traces. Run ./Scripts/replay-corpus.sh first.' >&2
  exit 2
fi
mkdir -p "$out"
swiftc -O -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/CheckAppRoutes.swift -o "$out/check-app-routes"
"$out/check-app-routes" "$cache/inputs.txt" "$cache/composed.txt" "$@"
