#!/bin/bash
# Development checks only. No live gesture capture or dispatch.
set -euo pipefail
cd "$(dirname "$0")/.."
d=.build/Verify
mkdir -p "$d"
if (( $# > 1 )); then echo "Usage: $0 [settings.json]" >&2; exit 2; fi
if (( $# )); then test -r "$1"; fi
./Scripts/replay-corpus.sh "$@" >"$d/replay.log"
tail -3 "$d/replay.log"
./Scripts/check-app-routes.sh >"$d/reference.log"
if (( $# )); then
    ./Scripts/check-app-routes.sh "$1" >"$d/routes.log"
    swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/CheckSavedRules.swift -o "$d/audit"
    "$d/audit" "$1" | tee "$d/audit.log"
fi
./Scripts/test-observation.sh
./Scripts/check-latency.sh | tee "$d/latency.log"
bash Scripts/check-turn-curves.sh >"$d/curves.log"
tail -1 "$d/curves.log"
python3 Scripts/CheckTurnVariants.py .build/TraceSearch/replay --extended --additional --confirmation | tee "$d/variants.log"
run_suite() {
    local log="$1"
    shift
    if ! "$@" >"$d/$log.log" 2>&1; then
        tail -25 "$d/$log.log" >&2
        exit 1
    fi
    echo "$log complete"
}
run_suite debug env FLOW_RENDER_DIR="$PWD/$d" swift test
swiftc -parse-as-library Sources/Flow/WindowMode.swift Scripts/CheckWindowMode.swift -o "$d/check-window"
run_suite window "$d/check-window"
run_suite pad ./Scripts/check-desktop.sh --offscreen-pad
run_suite sessions ./Scripts/check-desktop.sh --offscreen-sessions
cat "$d/sessions.log"
run_suite session-results ./Scripts/test-session-results.sh
if (( $# )); then
    run_suite saved-sessions .build/Desktop-offscreen-sessions/FLOW-Desktop "$1"
    cat "$d/saved-sessions.log"
fi
swiftc -package-name FLOW -parse-as-library -D FLOW_TURN_TESTS Sources/FlowCore/*.swift \
    Scripts/ApplyRecommendedTurns.swift Scripts/TestApplyRecommendedTurns.swift -o "$d/check-migration"
run_suite migration "$d/check-migration"
run_suite package ./Scripts/build.sh
# Optimized code with the same test hooks as the debug suite. The app itself never has them.
run_suite release swift test -c release -Xswiftc -DDEBUG
codesign --verify --deep --strict .build/FLOW.app
cmp .build/FLOW.app/Contents/Resources/FlowRibbon.icns Design/Brand/FLOW.icns
.build/FLOW.app/Contents/Helpers/ContactSource --inventory | tee "$d/device.log"
echo "Local verification complete. Run Scripts/release-preflight.sh separately for distribution."
