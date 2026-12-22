# FLOW 0.3.1 · movement checks

Installed locally on macOS 27.2.1, Apple silicon, build 4. [Previous implementation and open release gates](../Studio-0.3/README.md)

## What happened on this Mac

The [completed physical check](Physical.md) in build 3 matched two intended slides. Pointing without a key triggered the volume preview in one of the five controls. No volume change occurred. The original seven results are preserved in that report.

## What changed

**Test Gesture** now has a sidebar entry and a button in Controls. It opens the automatic comparison without starting touch capture. A separate primary button starts an optional, self-paced movement check. [Compact test render](Movement.png)

A finished physical check now saves the most recent summary to `~/Library/Application Support/local.flow.studio/Practice/movement-latest.json`. The seven prompts and outcomes are retained with completion time, edge, activation name, misses and unintended matches. The file excludes raw finger coordinates and app identifiers. The previous version did not retain the underlying contact stream, so those seven movements cannot be replayed against another mode.

## Automated comparison

Observed in the installed app under the unchanged Default right-edge rule. Each method receives two synthetic intended motions suited to the method, plus six simulated controls. A sixth control adds pointing immediately after a modifier press to the previous five. An accidental shape matching the intended movement can always pass the same rule.

| Activation | Intended | Unintended | Collision |
| --- | --- | --- | --- |
| Slide only | 2/2 | 1/6 | Pointing without a key |
| Fresh Option + Slide | 2/2 | 1/6 | Pointing just after pressing Option |
| Hold 500 ms + Slide | 2/2 | 1/6 | Pointing after resting on the edge |
| Inward turn | 2/2 | 0/6 | None in these examples |

Inward turn is the first candidate for a future physical trial. It requires an inward movement before the vertical slide. The proposed edit was opened for review and cancelled. Default, Finder, Safari, Xcode and Music would all inherit that activation change. Live actions stayed off. The comparison does not estimate everyday reliability.

## External recording replay

The [OpenGestures fixture suite](https://github.com/01wil/OpenGestures/blob/a53017dc289366031b6fc68ca8909b6fb500a177/Tests/RecognizerTests/FixtureTests.swift) distinguishes recorded gestures from negative examples. The [fixture directory](https://github.com/01wil/OpenGestures/tree/a53017dc289366031b6fc68ca8909b6fb500a177/Tests/RecognizerTests/Fixtures) supplied 25 public recordings. The [EdgeControl synthetic trace helper](https://github.com/leecdiang/EdgeControl/blob/fbac05829d7ad295fbd7a1ce3830abdb35b5219a/EdgeControlTests/Helpers/SyntheticTouchTrace.swift) and [SlideSense engine tests](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Tests/SlideSenseCoreTests/SlideEngineTests.swift) were additional references for constructed paths and cancellation coverage.

Run `./Scripts/replay-recordings.sh` from the project root, or pass a local OpenGestures clone containing the pinned revision as its first argument. The script fetches data under the ignored .build directory and compiles FLOW's own [adapter](../../../Scripts/ReplayRecordings.swift) and FlowCore. External Swift source is neither executed nor included in the app. Only summary counts and fixture names are retained in the [results](Recordings.log).

With direct activation on all four edges, the right-edge upward recording yielded exactly one positive volume proposal on lift. The other 24 recordings, including cross-edge swipes, taps, rotation, pinch and two unclassified sequences, produced no proposals. These are FLOW-specific expectations for this corpus. The fixtures lack pressure-area equivalents, button state, app changes and the user's exact pointing motion. This run cannot validate palm-size discrimination, physical haptics or the proposed inward turn.

## Verification

- [Debug](Debug.log) passed 108 tests. [Release](Release.log) passed 99, with nine debug-only fixture cases in the debug suite. The suites overlap.
- `./Scripts/build.sh` packaged the app. Strict deep code-signature verification passed. [Hashes](Build.sha256) matched the installed executable, helper, metadata and resources.
- Verified both routes to Test Gesture were visible, the sidebar opened the automatic results, and the inward-turn draft could be reviewed and dismissed. Both saved configuration files matched their pre-install checksums.
- Future changes should run recorded replay, synthetic interruption and profile checks first. Request new physical input only for missing hardware evidence or a specific unresolved motion.
