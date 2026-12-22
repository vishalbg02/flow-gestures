# P0n · Configurable modifier + physical right-edge slide

## Physical run · 20 December 2026

[Saved report](trial.json) · [Per-step results](verdict.txt) · [Evidence hashes](evidence.sha256) · [SlideSense comparison](../../../Documentation/Planning/SlideSense-Comparison.md)

**Keep P0 open.** Option + slide recognized every deliberate gesture. It also recognized every vertical pointing movement that started with Option held. All 36 prompts completed with Finder, Safari and TextEdit verified in front. A passing audit verifies the record. The recognizer still fails the false-activation criterion.

| Frontmost app | Correct first in-zone slide attempts | False triggers on Option-held vertical pointing | False triggers on other controls |
| --- | --- | --- | --- |
| Finder | 4/4 | 2/2 | 0/6 |
| Safari | 4/4 | 2/2 | 0/6 |
| TextEdit | 4/4 | 2/2 | 0/6 |
| Total | 12/12 | 6/6 | 0/18 |

There were no wrong directions. All six unmodified pointing actions and three each with Shift, early Option release, late Option press and sideways motion were rejected. Six of 24 completed controls triggered, or six of 25 including the in-zone retry. The two retries were one misplaced start and one early lift. There were no skips, focus losses, stale frames or contact gaps. Four of 15,101 frames were excluded pending focus verification. Volume writes and filtered movements were both zero. The contact helper exited.

The run lasted 254.9 seconds and ended at 18:13:08 IST. For deliberate slides the median from contact to recognition was 744 ms including reaction time. The median per-attempt interval from crossing 2.5% displacement to recognition was 56 ms. This is a movement interval, not a measure of system latency. The guide cued slides immediately and paused before pointing. Fitting a timeout to this difference would learn the guide's timing. The control mix also differs from [P0m](../P0m/README.md), so the two counts cannot establish a percentage reduction in everyday errors.

### Can a longer slide separate these actions?

For each completed slide and Option-held vertical pointing attempt, take the absolute value of `verticalPercent`, the largest vertical excursion truncated to whole percentage points. Count attempts reaching each minimum distance. This is an offline check of one feature. The summaries lack the entry height and frame sequence needed to replay a recognizer.

| Minimum travel | Intended slides reaching it | Option-held vertical points reaching it |
| --- | --- | --- |
| 22% | 12/12 | 4/6 |
| 24% | 11/12 | 3/6 |
| 28% | 3/12 | 0/6 |

22% was the largest whole-percent threshold preserving every deliberate slide. 28% was the smallest excluding all six conflicting controls. Even allowing separate thresholds by direction leaves a conflict. All three downward pointing movements traveled 26–27%, while one deliberate downward slide reached only 22%. **Do not increase travel as the sole fix.** Test an explicit arming action with the same timing for both tasks.

## Design

Protocol 15 opens with Option selected, with Shift, Control and Command alternatives. A separate 500 ms hold option runs [protocol 14](../P0m/README.md). The selection is fixed while running and resets to Option after quitting. The guide shows the selected key and checks the frontmost application throughout. Neither cross-app mode opens an audio controller or a pointer filter.

The modifier must be the only active key among Option, Shift, Command, Control and Function on the first accepted contact sample and remain selected through recognition. Releasing it or adding another modifier before recognition blocks the rest of that touch, even after a repress. Caps Lock is ignored. The detector uses the existing physical 12% strip, 6.5% vertical travel and direction and palm checks. Modifier mode removes the 500 ms settling delay. A recognition already recorded before release remains in the report.

The app samples current modifier state while processing contact frames and refreshing the display. It does not install a keyboard event monitor or capture typed text. A transition entirely between samples might be missed. The report keeps the configured key, state categories and timing summaries. It contains no raw key or touch stream.

Each of Finder, Safari and TextEdit receives 12 prompts. The four intentional gestures use the selected key, twice in each direction. The eight ordinary actions are two paused vertical moves without a key, one with an alternate key, one releasing the selected key before movement, one pressing it after touchdown, one sideways move with the selected key and two vertical pointing movements with the selected key already held. Those last two intentionally reproduce the physical activation pattern. They count as false activations when the detector fires. Results are grouped separately to show the residual conflict.

The prompt controls the instructions and validates the requested physical action. It never enables or disables recognition. Missed placements are counted separately. Incorrect key sequences, short movements, interruptions and retries remain distinct from completed steps. A negative attempt that fires before a retry is still reported. The ten-minute cap and focus checks are carried over from protocol 14. The session measures detection, without establishing stabilized cursor behavior or everyday error rates.

## Verification

[Build checks](build.txt) · [Build hashes](build.sha256) · [Signing](signing.txt) · [Helper lifecycle](helper.txt) · [Audit](check.py)

Run `python3 Evidence/P0n/check.py Evidence/P0n/trial.json` from TrackpadLab after archiving a physical run. The audit checks app coverage, key timing, contact sampling, disabled controls and score consistency. These checks are separate from gesture accuracy. All four selectable modifiers have synthetic coverage.
