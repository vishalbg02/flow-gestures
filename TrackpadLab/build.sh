#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/staged/FLOW Trackpad Lab.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers"
cp Info.plist "$app/Contents/"
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
xcrun clang -std=gnu11 -Wall -Wextra -Wno-unused-parameter -O2 Sources/ContactSource.c -framework CoreFoundation -o "$app/Contents/Helpers/ContactSource"
xcrun swiftc -swift-version 5 -O Sources/Edge.swift Sources/Audio.swift Tests/Replay.swift -o .build/replay
.build/replay
xcrun swiftc -swift-version 5 -O Sources/Edge.swift Sources/Guide.swift Tests/GuideTest.swift -o .build/guide-test
.build/guide-test
xcrun swiftc -swift-version 5 -O Sources/Edge.swift Tests/Direction.swift -o .build/direction
.build/direction
xcrun swiftc -swift-version 5 -O Sources/Edge.swift Sources/Audio.swift Tests/AudioCheck.swift -o .build/audio-check
xcrun swiftc -swift-version 5 -O Sources/Pointer.swift Tests/PointerTest.swift -o .build/test-pointer
.build/test-pointer
xcrun swiftc -swift-version 5 -O Sources/Background.swift Tests/FocusTest.swift -o .build/test-focus
.build/test-focus
xcrun swiftc -swift-version 5 -O Sources/{Field,Guide,Edge,Audio}.swift Tests/FieldTest.swift -o .build/test-field
.build/test-field
xcrun swiftc -swift-version 5 -O Sources/{Everyday,Edge}.swift Tests/EverydayTest.swift -o .build/test-everyday
.build/test-everyday
xcrun swiftc -swift-version 5 -O Sources/{Stress,Edge,Speed,Probe}.swift Tests/StressTest.swift -o .build/test-stress
.build/test-stress
xcrun swiftc -swift-version 5 -O Sources/{Activation,Edge,Speed}.swift Tests/ActivationTest.swift -o .build/test-activation
.build/test-activation
xcrun swiftc -swift-version 5 -O Sources/{CrossTrial,Edge,Speed}.swift Tests/CrossTest.swift -o .build/test-cross
.build/test-cross
xcrun swiftc -swift-version 5 -O Sources/*.swift -o "$app/Contents/MacOS/TrackpadLab"
python3 sign-local.py "$app/Contents/Helpers/ContactSource" "$app"
codesign --verify --strict --deep "$app"
codesign -dr - "$app"
if [[ "${1:-}" != "--stage" ]]; then
    dest=".build/FLOW Trackpad Lab.app"
    if pgrep -f -q -x "$PWD/$dest/Contents/MacOS/TrackpadLab"; then
        echo "Quit the running lab first. Signed build retained in .build/staged." >&2
        exit 1
    fi
    if [[ -d "$dest" ]]; then mv "$dest" ".build/previous-$(date +%s).bundle-backup"; fi
    mv "$app" "$dest"
fi
