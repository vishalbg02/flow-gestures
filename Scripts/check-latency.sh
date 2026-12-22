#!/bin/bash
# Compile the isolated decision benchmark with optimizations enabled.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/Latency
mkdir -p "$out"
swiftc -O -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/CheckLatency.swift -o "$out/check-latency"
"$out/check-latency"
