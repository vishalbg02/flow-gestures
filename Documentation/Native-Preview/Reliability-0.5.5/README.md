# FLOW 0.5.5 · Repeated gestures and device changes

22 December 2026 · Build 13 · Apple silicon · macOS 27.2.1 · Development build

## In the app

**Gesture check** automatically runs a sequence of slides through one recognizer. Each enabled edge gets both directions at three speeds. The simulation interrupts one stroke, then retries it on the same recognizer. The results separate unintended actions during interruptions from missed follow-up slides. Expand **Repeated slides** for details. These examples use simulated levels and playback. Opening the page leaves real input off.

[Repeated slides](Repeated.png) · [Example with a blocked edge](RepeatedWarning.png)

**Check changes** can now limit an activation and sensitivity edit to one inheriting app. The Default rule and existing overrides stay intact. **Undo limit** returns to the full draft. Bottom double taps share the bottom activation key. The review identifies that dependency before saving.

[Dark review](ActivationScopeDark.png) · [Light review](ActivationScopeLight.png)

Images use test data. The blocked zone and device states are examples.

## Reliability changes

- Rounded side turns use a second measurement near the bend. A sparse pair of samples can show that the minimum depth was reached in time. The new interpolation applies only to side edges. Slide distance, release, direction and continuous contact are still checked.
- Live capture measures warmup from the helper’s ready signal and checks both sampling and delivery times. It drops malformed contact packets and releases the current preview and pointer stabilization when the first shutdown signal arrives.
- The display controls stage a drag until release. They check the display and brightness before a write and read the result afterward. A delayed display response can produce an unverified message. FLOW does not retry the write.
- Audio checks revalidate the device, volume, mute and capabilities. A changed route or unexpected readback invalidates the edit.

## Evidence

| Check | Result |
| --- | --- |
| Final XCTest suites at `38cc61b` | 298 debug and 280 optimized tests passed. A separate GitHub checkout passed all 298 debug tests. Counts overlap. |
| Saved profile sequences | 120/120 interruptions blocked and 120/120 follow-up slides matched. All 12 configurations passed these checks, including the original saved configuration. |
| Other ordinary movement simulations | 50/50 deliberate matches and 15/170 unintended matches under the saved rules. The suggested turn draft retained 50/50 with 0/170 unintended matches. The saved rules remain unchanged. |
| Continuous mixed sequences | 4,800 interruptions and 4,800 recoveries across five modifier choices, axis and media reversal, five profiles and two configurations. Separate checks cover pins, exclusions, disabled edges and timed holds. |
| Rounded side turns | Original 9,000 synthetic paths improved from 8,982 to 9,000 correct. Eight additional seeds produced 23,995/24,000, up from 23,942. Across both sets 71 misses were recovered, no previous matches were lost and five misses remain. Another 1,920 constructed curves passed. |
| Public data | 656 recordings × 5 profiles × 13 simulated keyboard conditions × 12 configurations gave 511,680 replays against the saved setup and its alternatives. Results matched the [0.5.4 baseline](../Progress-0.5.4/README.md). A single recording still produced five bottom proposals with simulated fresh Option across the saved profiles. All four configurations with a center turn had zero bottom actions and previews. |
| Simulated helper lifetime | 48 intervals of 615 seconds with alternating exit and EOF ordering. All 2,928 bottom slides matched and 47 held contacts crossing a restart were discarded. The test advances synthetic clocks. Physical uptime, battery cost and memory use over a workday remain unmeasured. |
| Local installation | The installed app, helper, property list and five resources matched the packaged hashes. Strict local signature verification passed, inventory detected one built-in device and startup reached ready without a capture helper. Settings, backup and both practice reports stayed byte-identical. |
| Packaging | Homebrew parsed the draft cask. Nine packaging and twelve staging checks passed. Seven release checks remain blocked by the absent team setting, signing teams, trusted Developer ID signatures and notarization evidence. |

## Repeat the checks

Run `./Scripts/verify-local.sh` with an optional local settings path. For a direct comparison with a preserved earlier replay executable, run `python3 Scripts/CheckTurnVariants.py .build/TraceSearch/replay /path/to/earlier-replay --extended`. The comparison fails on any lost previous match. The [source inventory](../Turn-0.4/Corpus/README.md) covers public recording limitations.

Use `./Scripts/test-homebrew.sh "$PWD/.build/FLOW.app"`, `./Scripts/test-prepare-release.sh` and `./Scripts/release-preflight.sh .build/FLOW.app` for packaging. No public release has been published.

Real-world reliability still needs physical use across supported Macs, device changes, pointer and haptic checks, and the independent setup study. Level writes were tested with simulated drivers. No live actions were dispatched during this verification. See the [launch checklist](../../Planning/Launch-Features.md).
