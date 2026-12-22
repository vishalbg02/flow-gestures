#!/bin/bash
# Offline checks only. Pin the expected public Developer ID team, e.g.
# FLOW_RELEASE_TEAM=AB12345678 ./Scripts/release-preflight.sh /path/to/FLOW.app
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -gt 1 ]]; then
    echo "Usage: FLOW_RELEASE_TEAM=YOURTEAMID $0 [path/to/FLOW.app]" >&2
    exit 2
fi
exec /usr/bin/swift "$root/Scripts/ReleasePreflight.swift" "${1:-$root/.build/FLOW.app}" "$root/Resources/Info.plist"
