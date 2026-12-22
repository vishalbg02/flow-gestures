# FLOW 0.4.2 · Inward turn feedback and app previews

21 December 2026 · Local build 7 · Apple silicon · macOS 27.2.1

## Physical practice result

The [saved result](Physical.json) came from the [0.4.1 guide](../Lesson/README.md) on the right edge of the built-in trackpad. FLOW recognized the upward turn on attempt 3 and the downward turn on attempt 2. These were two completed directions with three retries. The old format contains no reasons for those retries. Practice had no ordinary pointing trials, no dispatched actions and no pointer filtering. The new cues have been tested with simulated input only.

## Changes

- [Practice](Small.png) shows when to turn with a green dot and a change of instruction. A checkmark means lift. The guide uses an inward distance of 8% of the pad width and a vertical distance of 20% of its height. The live thresholds are unchanged.
- [Retry hints](Retry.png) explain the observed movement after lift. [Down](Down.png) begins after a successful upward turn. [Completion](Done.png) shows the attempt counts. Future completed sessions save one count per retry category and direction locally, without coordinates or app names. A partial practice leaves the prior result intact.
- [Preview apps](Apps.png) runs a sample through each saved profile, with sound and media assumed available. It respects overrides, exclusions, pins and pause. It invokes no actions. The images here use test fixtures.

## Verification

[Debug](debug.log) passed 151 tests and [release](release.log) passed 137. The suites overlap. The [public replay](replay.log) covered 656 files from 19 projects and produced zero inward-turn previews or proposals. Per-file results and controls matched the [previous corpus](../Corpus/README.md) byte for byte. All 96 constructed turns matched on lift and all 96 second-contact interruptions were blocked. The public data lacks labeled intended inward turns.

The [generated curve sweep](curves.log) produced 1,800 matches in 1,920 examples across both sides, both directions, eight inward distances, three heights, five bend shapes and four sample densities. All 240 examples at 8% matched. The misses include very rounded bends and short horizontal segments. These are engineering checks, not an estimate of user accuracy.

The installed [bundle hashes](Build.sha256) matched the packaged files. The local ad hoc signature passed strict deep verification. The installed app loaded the original 3/2 result and displayed both preview directions. Default and Finder showed volume, Music showed next or previous track, Safari showed Notes and Calculator, and Xcode showed Terminal and Documentation. The settings, prior settings and physical result retained their original hashes. Live gestures and sound stayed off and no capture helper was running at the final check.

## Reproduce from the project root

```sh
mkdir -p .build/Coach
FLOW_RENDER_DIR="$PWD/.build/Coach" swift test
./Scripts/build.sh
swift test -c release
bash Scripts/check-turn-curves.sh
./Scripts/replay-corpus.sh "$HOME/Library/Application Support/local.flow.studio/settings.json"
codesign --verify --deep --strict .build/FLOW.app
```

The replay command uses this Mac’s saved right-edge turn configuration. [Release qualification](../../../Planning/Launch-Features.md) still includes everyday use, device coverage and signing for distribution.
