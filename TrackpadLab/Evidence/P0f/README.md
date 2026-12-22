# Protocol 7 · Edge stress with pointer stabilization

The [previous session](../P0e/README.md) showed 11 holds in 18 ordinary contacts. This run checks for movement lost during those holds. It repeats the same 18 foreground actions and two deliberate slides with no audio adapter. The second and third sideways prompts explicitly ask for a pause before moving to cover the hold threshold. The prior session had no equivalent pointer measurements, so comparing absolute cursor displacement or delay between builds is not possible from these two runs alone.

## Hardware result · 17 December 2026

**Keep P0 open.** The [physical run](trial.json) finished at 20:08:37 IST in 96.52 seconds. All 20 prompts were completed. The [independent check](verdict.txt) flags pointer interference and one unintended slide. Both intentional slides were recognized with zero sampled drift. The lab made no volume changes. The sensor helper stopped, and the archived report matched both local copies.

| Prompt | Observed | Actions with nonzero movement blocked | Nonzero events blocked | Slide detections |
|---|---:|---:|---:|---:|
| Tap | 3 | 0 | 0 | 0 |
| Rest | 3 | 0 | 0 | 0 |
| Sideways | 3 | 3 | 33 | 0 |
| Drag | 3 | 1 | 29 | 1 down |
| Scroll | 3 | 0 | 0 | 0 |
| Palm prompt with additional contact | 3 | 0 | 0 | 0 |
| Intentional up and down | 2 | 2 | 106 | 2 correct |

The single tap retry lasted 5.52 seconds and accounted for 16 additional nonzero events. The total is 184 nonzero events out of 260 filtered events. All 5,342 contact frames were processed without recorded stale frames or gaps. There were no tap timeouts or unidentified senders. The filter affects ordinary movement even in the absence of a slide.

On steps 7–9, the two-point cursor threshold followed the finger motion threshold by 80, 72 and 96 ms. All three sideways strokes reached the hold. The first drag (step 10) reached the hold, registered a downward slide and generated a real drag event. Its threshold difference was 544 ms. The other two drag attempts had no hold, no filtered events and differences of 32 and 8 ms. All three drags eventually moved the pointer. The record does not resolve the exact order of the first click and the downward detection. The previous observation-only run had zero detections, but the trials use different physical strokes and cannot establish what caused the false recognition.

The current gate starts filtering after a stationary hold, before the user has established vertical intent. Test a direction check before suppressing movement, abort promptly on horizontal travel or button input, and measure the drift trade-off. Keep audio disabled until the drag false activation and sideways interference are resolved.

## Measurements

The gate applies to every eligible contact, independent of the prompt. Only fresh mouse movement identified as originating from the built-in trackpad can be filtered. The lab must have focus and its window must be key. A button press, second contact, loss of focus, stale frame, exit from the recognizer, skip or stop releases the gate. The lease expires after 75 ms without renewal and has a four-second limit. Scroll, click and drag events are not filtered.

The report separates all suppressed events from events with nonzero horizontal or vertical deltas. Sums of absolute event deltas are movement units, not screen points. Peak cursor displacement is measured from the initial position to the farthest sampled position through lift. Finger motion begins at 1% of normalized pad travel. Cursor motion begins at two points of displacement. The difference in the two timestamps is a rough onset comparison. It includes differences in sensor and event delivery, pointer acceleration and threshold choice. No raw cursor positions are saved.

The [independent checker](check.py) flags any nonzero movement suppression during ordinary actions, even on retries. It also checks that at least two sideways trials reached the hold, drag and scroll events arrived, deliberate slides moved the cursor at most three points each with physical movement filtered, and volume writes stayed at zero. Each category is small and palm trials establish extra contact only.

## Reproducibility

[Build and synthetic checks](build.txt) · [Source and binary hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper checks](helper.txt)

Run `python3 Evidence/P0f/check.py path/to/pointer-stress-report.json` from TrackpadLab. An interrupted or skipped test cannot establish full coverage.
