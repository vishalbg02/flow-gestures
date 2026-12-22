# Protocol 9 · Repeated slide speeds and palm controls

The [previous direction test](../P0g/README.md) saw 132.69 points of drift on the downward stroke and 19 nonzero filtered events during a palm prompt. This experiment tests an earlier response to vertical motion and a contact-size check. The changes are limited to the new guided speed test. No volume adapter is created.

## First hardware run · 17 December 2026

The [first run](trial.json) completed all 28 prompts in 126 seconds. The [checker](verdict.txt) found 17 of 18 slide directions correct and only 7 of 18 within three points. Peak displacement reached 131.78 points. All three palm prompts were vetoed when the second contact arrived. No ordinary contact caused a slide or lost nonzero movement. Both drag button presses preceded the 150 ms hold, leaving delayed drag coverage incomplete. No volume changes, stale frames or contact gaps occurred.

| Requested pace | Median travel time | Within 3 points | Maximum drift |
|---|---:|---:|---:|
| Slow | 588 ms | 2/6 | 79.43 pt |
| Medium | 336 ms | 2/6 | 89.77 pt |
| Fast | 220 ms | 3/6 | 131.78 pt |

Measured timings placed four slides in the slow bin and fourteen in medium. No slide met the fast cutoff. A separate retest was prepared to investigate the movement that preceded direction confirmation.

## Test design

The 28 prompts cover two rests, three palm placements, three sideways movements, two delayed drags and nine up/down pairs. Three pairs are requested at each speed. The guide requires a fresh contact for each attempt and counts detected slides independently of the prompted direction. The motion filter receives no prompt labels.

- After a 150 ms hold, fresh, identified built-in pointer events with dominant vertical motion can trigger filtering before the next sensor frame. Horizontal motion cancels this early check. Full filtering uses the direction rule from protocol 8. The old 75 ms lease, hard expiry, focus, button, device and release checks still apply. There is no cursor warp.
- A second contact vetoes the stroke through lift. The helper uses the [reference ABI fields](https://github.com/Kyome22/OpenMultitouchSupport/blob/15c6bb0c6a2d2858559493a28ab23f7ac58648a3/Framework/OpenMultitouchSupportXCF/OpenMTInternal.h) for the first contact ellipse only in this mode. The app uses the product of its axes as a relative size estimate. It compares with the median of up to 32 early unpressed samples across contacts, starting after 12 samples. Two consecutive samples above 2.4 times the reference, or above both 1.35 times the reference and 1.8 times the contact's starting size, veto the stroke. Missing size never counts as a size detection. These are experimental thresholds. An additional contact during a palm prompt does not identify anatomy or independently validate the size threshold.
- The app interpolates passage from 2% to 14% of pad height along the prompted direction. Under 170 ms is fast, 170 to under 450 ms is medium and 450 ms or longer is slow. The user is asked to travel at least 16% overall. The timing excludes reaction and lift. These lab bins are separate from the requested speed labels.
- The target is at most three points of sampled peak cursor displacement per completed deliberate stroke and no nonzero movement lost during ordinary actions, including retries. Repeated speed coverage requires at least two measured strokes per direction in each bin. The report keeps retries and skipped checks separate.

## Verification

[Build tests](build.txt) · [Source and binary hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper lifecycle checks](helper.txt)

Run `python3 Evidence/P0h/check.py path/to/speed-report.json` from TrackpadLab. The test is foreground-only on this Mac. Unmeasured or incomplete trials cannot establish reliability.
