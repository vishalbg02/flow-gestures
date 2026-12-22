# FLOW 0.7.0 · Precise slides and safer controls

Build 20 · 22 December 2026 · Apple silicon · macOS 27.2.1 (26B131)

## Try a level change

In **Gestures**, choose an edge and select the question mark beside Activation. FLOW explains how to start that rule and describes possible interactions with macOS clicks, selections and keyboard shortcuts. These tips describe common behavior. FLOW does not inspect custom shortcuts in other apps.

<img src="GesturesCompact.png" width="610" alt="Compact dark preview with activation help beside Fresh Option and Slide">

The on-screen pad uses the same step rounding, sensitivity scaling, brightness floor and limits as a recognized level slide. Arrow keys move one step. Haptic previews respect the selected pattern. The illustration skips physical activation and uses simulated starting values. **Settings → Slide feedback** shows whether any profiles have a volume or brightness assignment that can use Shift + Option. When always-fine steps are enabled, the optional chord remains independently configurable.

A bottom-edge double tap used to inherit the precision chord when that edge adjusted a level. The matcher now accepts the chord only for eligible slides. With the usual modifier, a double tap can still play or pause, mute or open Quick Tools according to the assignment.

## Edit one profile safely

<img src="Editor0.png" width="445" alt="Profile editor showing inherited actions and the swap control">

Swap left and right in a draft. Undo restores which actions inherit from Default and which were local. It preserves sensitivity, activation and other edits. Quick Tools rechecks the selected destination and the original app. A stale choice cannot launch. Passive checks also block manual sound and media controls and tool launches.

## Check for a source update

<img src="SourceUpdates.png" width="440" alt="Simulated release card showing how to verify a source archive">

This image uses a fictional 0.10.0 release. Checks start off. A manual check is available in Settings. The optional check runs at most once a day on eligible launches. A local archive is checked against the size and SHA-256 published by GitHub. Installation stays manual. The private repository has no public update feed. See the [source guide](../../Planning/Source-Release.md).

## What was tested

The app code was built at `362fc35`. The standalone timing script was added in `004d40d`. The numbers describe this development Mac and these fixtures.

| Check | Result |
| --- | --- |
| XCTest | 341 debug and 319 optimized passed. The suites overlap. Debug includes the process fixtures. |
| Precision | 240 slide combinations, 24 bottom-tap combinations and 144 level comparisons passed. The new tap regression reproduced the bug before the fix. |
| Saved rules | 50/50 intended, 0/170 unintended. All 120 interruptions blocked and 120 follow-up slides recovered. |
| Public input corpus | 656 files × 5 profiles × 13 key states. Zero proposals and zero preview frames in 42,640 passes. [Provenance and limitations](../Turn-0.4/Corpus/README.md). |
| Transformed paths | 1,920 correct releases, 1,920 blocked extra fingers and 1,920 blocked app changes. |
| Noisy generated turns | 32,999/33,000 plus 29,999/30,000 additional paths. Two misses, one each for seeds 282571 and 451006. No threshold was loosened. |
| Reconnection | Three 615-second boundaries with simulated uptime, actual child processes and real pipes. Early exit, nonzero exit, missing handshake, malformed input, stale EOF and shutdown passed. The separate C fixture exercised the 1,805-second observation helper deadline. |
| Local upgrade | Ad hoc signatures verified. All eight installed files matched the build. Settings, Undo backup, stored turn and draft reports and the stopped everyday report were unchanged. The guide reopened with no capture process. |
| Source route | Repeated archives matched. Seven snapshot alterations were rejected. 341 XCTest cases passed from unpacked source. An isolated Homebrew prefix exercised install, 0.6.1 → 0.7.0 upgrade, launcher, signature and removal with test settings preserved. |
| Optional prebuilt route | 9 cask and 12 staging checks passed. Seven release checks remain blocked by missing team, Developer ID and notarization evidence. |

### Decision timing

The optimized [benchmark](../../../Scripts/CheckLatency.swift) measured 32,000 calls using a monotonic clock, four edges and two directions. Numbers below are nanoseconds. At this scale clock resolution contributes to the reading. A lift returns a proposal. No command is sent.

| Profiles | Event | Samples | p50 | p95 | Max |
| ---: | --- | ---: | ---: | ---: | ---: |
| 5 | Initial contact | 8,000 | 292 | 334 | 833 |
| 5 | Lift | 4,000 | 42 | 84 | 125 |
| 5 | Second finger | 4,000 | 83 | 84 | 208 |
| 100 | Initial contact | 8,000 | 1,042 | 1,083 | 14,417 |
| 100 | Lift | 4,000 | 42 | 84 | 208 |
| 100 | Second finger | 4,000 | 83 | 84 | 291 |

The timings exclude hardware sampling, pipe transport, queueing, action adapters and screen updates. See the [performance plan](../../Planning/Feasibility.md#performance-plan).

### Reproduce

From the repository root on a development Mac, run

```sh
./Scripts/verify-local.sh
python3 Scripts/CheckTurnVariants.py .build/TraceSearch/replay --extended --additional
./Scripts/test-source-release.sh
./Scripts/test-source-tap.sh 9cdd135
```

The first command accepts an optional path to a local settings file for read-only checks of those exact rules. The Homebrew tests use local archives and temporary prefixes. Public downloads and upgrades on a clean Mac still require verification.

## Still open

The [30-minute everyday test](../Everyday-0.5.9/README.md) remains user-started. Its last stopped report covers 123 seconds. No new physical trial, permission change, live media command or pointer filtering was part of this update. Actual everyday accuracy, hardware feedback, sleep and wake behavior, additional Macs and independent onboarding remain unqualified. See the [inventory and release review](../../Planning/Source-Inventory.md) before public distribution.
