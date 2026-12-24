#!/bin/bash
# Reuse the offscreen session binary and FlowCore compiled by check-desktop.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/Desktop-offscreen-sessions
runner="$out/FLOW-Desktop"
if [[ ! -x $runner || ! -f $out/FlowCore.o ]]; then
    echo "Run ./Scripts/check-desktop.sh --offscreen-sessions first." >&2
    exit 2
fi
work=$(mktemp -d .build/session-fixtures.XXXXXX)
trap 'rm -rf "$work"' EXIT
cat > "$work/Fixtures.swift" <<'SWIFT'
import Foundation
import FlowCore

@main struct Fixtures {
    static func main() throws {
        let directory = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        var disabled = Config.factory
        for i in disabled.profiles.indices {
            for trigger in Trigger.allCases { disabled.profiles[i].bindings[trigger] = .off }
        }
        for (name,config) in [("straight",Config()),("disabled",disabled),("turn",Config.factory)] {
            try JSONEncoder().encode(config).write(to:directory.appendingPathComponent(name + ".json"))
        }
    }
}
SWIFT
swiftc -swift-version 5 -package-name FLOW -parse-as-library -I "$out" "$out/FlowCore.o" \
    "$work/Fixtures.swift" -o "$work/fixtures"
"$work/fixtures" "$work"
echo '{' > "$work/broken.json"
(cd "$work" && shasum -a 256 *.json > before.sha256)

check_session_result() {
    local name="$1" expected="$2" pattern="$3" code=0
    "$runner" "$work/$name.json" > "$work/result" || code=$?
    if [[ $code != "$expected" ]] || ! grep -Eq "$pattern" "$work/result" ||
       { [[ $code != 0 ]] && grep -q '^PASS' "$work/result"; }; then
        echo "Unexpected result for $name, exit $code"
        cat "$work/result"
        exit 1
    fi
    echo "PASS $name (exit $code)"
}
check_session_result turn 0 '^PASS session outcomes'
check_session_result straight 1 'unintended [1-9][0-9]*/'
check_session_result disabled 1 '^FAIL no enabled actions'
check_session_result broken 2 '^FAIL could not read'
check_session_result missing 2 '^FAIL could not read'
test ! -e "$work/missing.json"
(cd "$work" && shasum -a 256 -c before.sha256)
