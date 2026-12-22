# FLOW · Compare gestures

20 December 2026 · Native preview · [Hardware results](../../../TrackpadLab/Evidence/P0q/README.md)

The self-paced guide confirmed 4/4 completed slides and also counted two confirmations during pointing. A prompt after every slide adds work and did not prevent the errors in this exercise. Keep the guide optional. Explore a distinct movement before considering live system actions.

## Source review

The following repositories were inspected at pinned commits. No external app was installed or run, and no third-party implementation was included. These design choices do not establish accuracy on this Mac.

| Project | What the source does | Decision for FLOW |
|---|---|---|
| SlideSense | [Checks a modifier at entry](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/SlideEngine.swift#L134-L149) and [optionally restricts side entry to the bottom quarter](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/EdgeGeometry.swift#L42-L57). | Keep both options. Neither separates otherwise identical movements inside the allowed area. |
| EdgeControl | [Tracks one contact from an edge, checks inward travel and vertical direction consistency](https://github.com/leecdiang/EdgeControl/blob/82d99ac2c71acde7c923bed84ba1c924f2ff083e/EdgeControl/Gesture/GestureEngine.swift#L156-L275). | Use a separate turning point so initial horizontal movement cannot change the preview level. |
| TrackpadEdge | [Uses two fingers, typing and palm checks, and rejects early vertical scrolling](https://github.com/IslamovMukhammad/TrackpadEdge/blob/d9110c300335592a29461e7a3c03257f6a8f2639/Sources/TrackpadEdge/Gesture/EdgeGesture.swift#L90-L149). | Keep a single finger and reject early vertical travel until lift. Do not intercept scrolling. |
| OpenGestures | [Separates inward swipes from along-edge slides by comparing motion components](https://github.com/01wil/OpenGestures/blob/a53017dc289366031b6fc68ca8909b6fb500a177/Sources/Recognizer/GestureRecognizer.swift#L283-L310). | Compare the same trajectories across competing motion rules. Include diagonals. |

## What shipped in this local preview

Choose **Compare** in Gestures on a side edge or open it from Overview. Select a path, edge and direction. Each comparison feeds identical generated frames through two copies of the native recognizer. The straight baseline assumes no modifier. The previous guide required a fresh Option press. This screen does not replay the user's physical test, which saved no raw paths.

**Use inward turn** explicitly saves a keyless activation for this profile and edge. Default settings also affect profiles that inherit the activation. Existing action and sensitivity are preserved. Free practice displays feedback with system actions disconnected. Choose another activation in Gestures to switch back.

Initial engineering values use fractions of the surface. Start inside the configured side zone. Travel inward by 5.5% of width before moving 4% of height vertically. Turn and slide vertically by 6.5% of height from that point. The recognizer allows 4.5% horizontal drift after turning and rejects additional fingers, clicks, changed contacts and interrupted samples. These are candidates for physical evaluation. A pointer movement with the same turn can still match.

## Evidence and limits

All 39 [automated tests](Tests.log) passed. Default simulated paths covered both edges and directions. Slide only accepted straight and diagonal paths. Inward turn accepted only the turning paths. Tests also covered old profile decoding, new profile persistence, reversal, cancellation, pause between contacts, starting zone, drift and the preview session. See [dark](Comparison.png) and [compact](Compact.png) layout fixtures.

The packaged app was opened on this Mac and its comparison was checked with the native UI. The local [build](Build.log) passed strict signature verification. Verify the [manifest](Build.sha256) from the workspace root with `shasum -a 256 -c Documentation/Native-Preview/Inward-Turn/Build.sha256`.

There is no physical accuracy result for this new gesture. Before enabling live level changes, compare real turns with straight, diagonal and curved pointing in the same zone. Verify foreground-app behavior and pointer coexistence separately. Repeating the same confirmation guide will not answer these questions.
