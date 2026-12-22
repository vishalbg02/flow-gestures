# Protocol 8 · Direction-aware pointer stabilization

The [previous stress test](../P0f/README.md) suppressed movement on all three sideways trials and one drag. This version retains the same 20 prompts and order, 12% strip, 150 ms hold and 75 ms maximum movement lease between fresh frames. There is no audio adapter in the stress test. The pointer filter remains limited to built-in motion with the foreground lab window active.

## Hardware result · 17 December 2026

**Keep P0 open.** The [recorded session](trial.json) ended at 20:15:46 IST. All 20 steps finished in 126 seconds, with five retries and no skips. The [independent audit](verdict.txt) flagged ordinary pointer interference and excessive drift on one deliberate slide. No volume writes, focus-related interruptions, filter timeouts, stale samples, contact gaps or unknown senders were recorded. The helper stopped, and the archived report matched both saved copies.

| Measure | Prior hold-only run | Direction-aware run |
|---|---:|---:|
| Unintended slides across 18 observed actions | 1 | 0 |
| Sideways movements with nonzero motion blocked | 3 / 3 | 0 / 3 |
| Drags with nonzero motion blocked | 1 / 3 | 0 / 3 |
| Palm prompts with nonzero motion blocked | 0 / 3 | 1 / 3 |
| Nonzero movement events blocked on 18 ordinary actions | 62 | 19 |
| Deliberate slides correctly recognized | 2 / 2 | 2 / 2 |
| Sampled upward drift | 0 pt | 1.03 pt |
| Sampled downward drift | 0 pt | 132.69 pt |

All three sideways motions reached the hold threshold. The new run blocked no movement on those steps. All three drags began with a button press before the hold threshold, unlike the problematic held drag in the prior run. These are different physical inputs. No conclusion about all delayed presses follows from this comparison.

On the second palm prompt the earlier recognition rule reported an upward slide on the same input. The new rule rejected the slide but blocked 19 nonzero movement events during that attempt. The additional contact cannot be identified anatomically from this stream.

The upward control stayed inside the three-point target. On the downward control the cursor crossed two points at 392 ms, the finger met the vertical-direction threshold at 408 ms and the recognizer counted the slide at 544 ms. The peak of 132.69 points was already present by the first eligible filter sample. These snapshots do not establish which individual events caused the jump. The filter still blocked 39 nonzero movements on this stroke.

A follow-up should repeat short upward and downward starts at several speeds, include delayed presses and palm placement, and distinguish pre-filter movement from later filtered travel. Keep audio off and preserve the same three-point maximum and ordinary-movement checks. Avoid adopting these settings for production until both checks pass.

## Decision rules

- A stationary hold only establishes a reference position. The filter waits for movement of at least 0.6% of pad height with normalized vertical displacement at least 2.5 times horizontal displacement.
- Before vertical intent, 0.5% horizontal travel with vertical travel less than 1.5 times horizontal travel cancels the attempt for detection purposes. After vertical intent, a sideways turn with at least 1% horizontal travel dominating the current short segment also cancels. Neither path can rearm until lift.
- A slide is counted after at least 6.5% vertical travel from the hold position with the same direction ratio. This is an experimental change from 3.5% and a ratio of 1.5 from first contact. The goal is to avoid committing to a slide on short movements during click preparation. The new thresholds need further validation on slow, diagonal and short deliberate slides.
- The earlier recognizer processes the same input independently and stores only its direction result. It cannot change the pointer or volume. This comparison does not replay a prior run or reproduce the effect of the old pointer gate.
- The lab also records the onset of vertical intent, recognition, first observed button press and the peak cursor displacement through filter eligibility. A nonzero mouse movement suppressed during any ordinary attempt, including a retry, is flagged for review. Each deliberate slide must have nonzero filtered input and at most three points of sampled displacement.

## Verification

[Build and synthetic tests](build.txt) · [Source and binary hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper lifecycle](helper.txt)

Run `python3 Evidence/P0g/check.py path/to/direction-stress-report.json` from TrackpadLab. The lab stores only step summaries. Physical palm type remains unverified, with additional contact used as a proxy. This short run is limited to the foreground lab on one Mac.
