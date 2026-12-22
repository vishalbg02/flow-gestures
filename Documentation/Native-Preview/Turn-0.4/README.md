# FLOW 0.4.0 · Inward turn

21 December 2026 · Local build 5 · Apple silicon · macOS 27.2.1

**The installed right edge now uses Inward turn.** Start with one finger near the side, move about 8% of the trackpad width toward the center, then turn up or down without lifting. Travel at least 12% of the height and lift. No key is required. The dotted guide shows the motion and respects Reduce Motion.

[Practice](Practice.png) · [Gesture editor](Gestures.png) · [Quick Tools](Tools.png) · [Workflow example](Workflow.png) · [Earlier physical results](../Movement-0.3.1/Physical.md)

## What changed on this Mac

The previous Slide only check matched both intended slides and one of five pointing or contact controls. The new comparison adds pointing just after a modifier press. Each method uses its own two intended movements. The same six control examples are tested for each method.

The installed review showed **2/2 → 2/2 intended** and **1/6 → 0/6 unintended** for each of the five profiles below in simulation. Only Default’s right-edge activation changed. The configuration and its one-step backup were compared after saving, accounting for the order of encoded dictionaries.

| Profile | Right-edge action preserved |
| --- | --- |
| Default and Finder | Volume |
| Safari and Xcode | Quick Tools with each app’s own choices |
| Music | Previous or next track |

Settings → Restore previous settings undoes this edit until another settings save. Sound, background gestures, screen-edge dwell, Window Pairs and pointer stabilization were off on inspection. No privacy settings were changed. The helper was idle. Test Gesture was left open without starting capture.

## Expanded public replay

[19 projects and 656 files](Corpus/README.md) cover everyday movement, palm cases, side gestures and constructed turns. The original OpenGestures-only results below remain a separate baseline.

## Evidence

The [OpenGestures data](https://github.com/01wil/OpenGestures/tree/a53017dc289366031b6fc68ca8909b6fb500a177/Tests/RecognizerTests/Fixtures) includes a straight right slide, two inward swipes and other contacts. **There is no labeled real inward turn in this dataset.** FLOW reads the JSON from the pinned commit and runs its own Swift code. The adapter leaves area unspecified because the recording format uses a different size measurement. It cannot establish real palm rejection.

| Input | Result |
| --- | --- |
| 25 original public recordings, played first | The straight-slide baseline proposed one upward volume change on lift. Inward turn on both sides produced zero proposals and zero preview frames. |
| 48 constructed turns assembled from two separate recorded motions | [Before](Before.log) 36/48, with every 12% approach missed. [After](Recordings.log) 48/48 across left and right, both directions, 6–12% approaches and 0.4×, 1× and 2.5× speed. |
| 192 interruptions of those constructed turns | No proposal after an extra contact, changed finger, interruption or click. |
| Separate generated motion tests | 480/480 intended turns passed with noise, speed, depth, side, direction and axis changes. All 574 fault injections blocked the action. |
| Same 25 recordings against five actual saved profiles | 125 replays, zero right-edge proposals or previews. An in-memory Slide only comparison produced five right-edge matches, one per profile on the straight slide. |
| Same constructed right turns against five saved profiles | 120 correct results with simulated sound and 120 with sound disabled. Volume stayed blocked in the disabled cases. All 120 app switches during contact cancelled. |
| Seven-step guided check with injected frames | Both axis settings scored 2/2 intended and 0/5 unintended. The test did not connect the helper or write a physical report. |

Reusing recordings across profiles checks routing. It does not increase the number of independent gestures. An ordinary pointer path with the same two legs can still match. Only a physical trial can show how a person actually performs the turn and whether everyday pointing collides with it.

The recognizer now tracks the furthest inward point until the vertical leg begins. It locks the pivot during vertical travel and rejects drift, excessive depth, or an interrupted contact until lift. Compare gestures now evaluates the whole stroke with LiveRouter, including the release threshold. Check changes shows simulated counts for each affected side rule before saving.

## Other features

- Controls → Sound → Open volume strip offers local drag, scroll and focused arrow keys. Opening the strip interrupts pending background input and pauses background gestures until it closes. Sound is opt-in. A fake output exercised cancellation, mute, focus, output changes and momentum.
- Quick Tools → Window Pairs offers same-display arrangement and Restore. It checks Accessibility access without prompting. Original frames live in memory until quit. Tests used fake windows for geometry, rollback, partial failure and changed displays. No actual windows were moved.
- Quick Tools → Rehearse a workflow previews app contexts, ordering, delays and requirements. Import and export support a versioned JSON recipe with up to 32 steps and 32 KiB. Imports stay in memory for review and use the receiving Mac’s bindings. The installed app handled adding, reordering and resetting a step. Tests covered the file format, missing apps and invalid files. Native file panels and real action execution were not exercised.

## Reproduce the checks

From the project root, run the first command for public fixtures alone. The second command adds an optional read-only audit of active right-edge Inward turn profiles on this Mac. It expects accessible right-edge zones and at least one supported right-edge turn rule. A local OpenGestures clone can replace the first argument.

```sh
./Scripts/replay-recordings.sh
./Scripts/replay-recordings.sh .build/open-gestures-data "$HOME/Library/Application Support/local.flow.studio/settings.json"
FLOW_RENDER_DIR="$PWD/.build/NativeChecks" swift test
./Scripts/build.sh
swift test -c release
codesign --verify --strict --deep "$HOME/Applications/FLOW.app"
```

[Debug](Debug.log) passed 142 tests, including ten debug-only checks. [Release](Release.log) passed 132. The suites overlap. [SHA-256 checks](Build.sha256) matched the installed app and packaged build for the executable, helper, metadata and all resources. The local ad hoc signature passed strict deep verification. No Developer ID signing identity was available.

## Remaining qualification

This is a local evaluation build. The [subsequent two-turn practice](Coach/README.md) on the built-in pad succeeded with retries. It did not measure unintended activations. The longer seven-step check has a separate summary. Wider daily use, multiple devices, lock and wake behavior, real window and audio integration, and distribution signing and notarization remain open. See [launch checklist](../../Planning/Launch-Features.md) and [earlier feature boundaries](../Studio-0.3/README.md).
