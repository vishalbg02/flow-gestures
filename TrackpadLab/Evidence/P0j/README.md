# P0j · Hold duration and accidental activation

## Physical run · 17 December 2026

[Saved report](trial.json) · [Independent count checks](verdict.txt) · [Audit script](check.py)

**Keep P0 open.** All three holds tied on the observed motions. The ordinary upward pointing check exposed an accidental activation at each setting. No default was changed outside the comparison.

| Active hold | Cued slides | Natural flicks | Max sampled slide drift | Accidental slides | Nonzero pointer events blocked during ordinary actions |
| --- | --- | --- | --- | --- | --- |
| 80 ms | 2/2 | 2/2 | 0 pt | 1/7 | 19 |
| 120 ms | 2/2 | 2/2 | 0 pt | 1/7 | 18 |
| 150 ms | 2/2 | 2/2 | 0 pt | 1/7 | 17 |

All 33 prompts completed in 210.3 seconds. There were no missed placements, skips or unconfirmed actions. Two drag attempts started with a press at 72 and 96 ms before their respective holds. Both were repeated without accidental activation or nonzero movement loss. All 12 intended slides matched on the first in-zone attempt. All six natural flicks measured fast over the fixed travel interval.

**Ordinary actions.** The 18 completed rests, taps, sideways moves, drags, scrolls and palm checks produced zero false slides and zero filtered nonzero movement. All three palm prompts registered an additional contact and activated the veto. This does not isolate the contact-size heuristic. For steps 19–21, the pointer remained stationary while the lab suppressed 54 nonzero events across the three upward pointing attempts. These were actual pointer failures in the foreground lab.

**Paired comparison.** On the same physical inputs each detector matched 12/12 intended slides and falsely triggered on 3/21 ordinary actions, or 3/23 including the two retries. Each detector agreed with the live setting on its assigned attempts. The first sampled movement of at least 1% of pad size occurred at 392, 312 and 296 ms for the three upward pointing attempts, despite the prompt asking for immediate movement. The earliest such movement on an intended slide was 168 ms. The natural flicks crossed that mark at 248–936 ms. These samples do not establish which threshold recovers early starts. No hold prevented the observed errors. This is a deliberately challenging mix of actions, so 3/21 is not an everyday usage rate.

**Next experiment.** Keep audio off. Compare shorter and longer pointing motions with equally long intentional slides, including starts spanning the three time thresholds. Log initial edge distance in coarse bands and test stricter entry zones passively before using them to filter the pointer. These particular pointing motions traveled 12–16% vertically and intended slides traveled 27–38%. The different prompted distances could explain that separation. Delaying recognition alone would still leave early pointer filtering to address.

The saved report contains 5,580 frames counted, zero stale frames, gaps, unknown or unmatched pointer sources, filter timeouts or volume writes. Audio was disabled. The capture helper exited. Installed code and helper signatures, build hashes and the two identical local report copies were verified.

## Design

Protocol 11 uses the same 12% physical right-edge strip, direction checks, contact-size guard and onset filtering as the speed retest. The app stays in front, with stabilization on and audio control off. Stop ends the session and Skip leaves an explicit gap in coverage. The ten-minute limit starts after settling.

Each block contains three prompts, one per hold. The live order rotates among 80/120/150, 120/150/80 and 150/80/120 ms. The app hides the assigned time on each prompt. Retrying keeps the assigned time. Only the live detector affects the pointer. Three additional detectors score the same contact stream with matching button, drag, scroll and palm exclusions. Their results compare recognition on identical movements. Cursor drift and filtered movement can only be attributed to the live setting.

- Ordinary actions include resting, tapping, sliding sideways after a hold, click-dragging, two-finger scrolling, adding palm contact and immediately pointing upward from the edge.
- Intended slides include three cued upward and three cued downward slides followed by three natural upward and three natural downward flicks. A full-length movement in the requested direction counts as an observation even when it starts before the hold and fails detection. Short or invalid movements are tracked separately.
- First in-zone results exclude misplaced starts, which have a separate aggregate count. The passive comparison reuses touches and does not multiply the number of independent observations. The active hold influences arrow timing on cued trials.
- An ordinary action can trigger a false slide or lose pointer movement independently. Check both, including in-zone retries. A filtered event with zero integer deltas is counted separately from nonzero motion. Cursor peak is sampled from contact onset to release. The target for intentional slides is at most three points.

## Verification

See [build checks](build.txt), [checksums](build.sha256), [signing requirement](signing.txt) and [helper lifecycle](helper.txt). Use `python3 Evidence/P0j/check.py Evidence/P0j/trial.json` from TrackpadLab to reconcile a completed, archived run. A REVIEW flag calls out a missed target or incomplete evidence. A single foreground comparison cannot establish a broad everyday false activation rate.
