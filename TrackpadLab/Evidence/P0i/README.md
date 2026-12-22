# Protocol 10 · Slide speed and palm retest

The [first speed run](../P0h/README.md) showed excessive cursor drift before the direction threshold. This build checks zero integer delta events within a fresh, confirmed hold as well as vertical events. A horizontal escape still passes through. This tests whether events whose integer deltas are zero can carry a cursor position change on this device. The test does not move the cursor programmatically or change volume. The recognition thresholds, early-event device checks, contact-size veto and measurement bins remain the same.

Delayed drags now require a hold. The guide displays the last measured travel time and the current target, and instructs the user to lift without reversing. The timings cover travel from 2% to 14% of pad height. Slow is 450 ms or more, medium is 170 to under 450 ms and fast is under 170 ms. The palm prompts measure a fingertip followed by another contact. The contact-size estimate is a separate heuristic and is not an anatomical classifier.

## Main hardware result · 17 December 2026

The [second 28-step run](trial.json) completed in 150.06 seconds. The [audit](verdict.txt) recorded 18 correct directions on 18 completed slides after retries, each with zero sampled peak cursor displacement. No volume writes, filter timeouts, stale frames or contact gaps occurred. The helper exited. The lab processed 7,514 frames and saved five retries. One early drag and four slide attempts were repeated. A retry on step 13 registered downward movement on an upward prompt. The completed-stroke score does not measure first-attempt reliability.

| Measured range | Up | Down | Median travel time | Maximum drift |
|---|---:|---:|---:|---:|
| Slow | 6 | 5 | 698 ms | 0 pt |
| Medium | 3 | 3 | 238 ms | 0 pt |
| Fast | 0 | 1 | 166 ms | 0 pt |

Each of the ten completed ordinary checks produced zero slide detections and zero filtered events with nonzero deltas. Five zero-delta events were filtered during controls. Both delayed drags reached the hold before button press. The lab observed a calibrated size signal and rejected all three additional palm contacts in the same frame that the extra contact appeared. These trials exercised the multi-contact path, with no evidence that the area-only rule fired first. They do not establish single-palm classification.

The main run does not meet the repeated fast coverage target. A separate six-stroke supplement uses the same recognizer, speed boundaries and pointer filter. The [supplement build](fast/build.txt) adds only a shorter test sequence and related presentation and report handling. The original and supplemental builds have separate [main](build.sha256) and [supplemental](fast/build.sha256) manifests.

## Six-flick supplement · 17 December 2026

The [six-flick run](fast/trial.json) ended at 22:46:43 IST after 25.10 seconds with one placement retry and no skips. The [supplement audit](fast/verdict.txt) confirmed speed coverage and flagged direction recognition and pointer stability. The helper exited. The run-specific and latest files matched the archived copy, and the tested build passed signature and hash verification.

| Step | Prompt | First 1% motion after contact | Measured travel | Hold recorded | Detected | Peak displacement |
|---|---|---:|---:|---|---|---:|
| 1 | Up | 824 ms | 77 ms | Yes | Up | 0 pt |
| 2 | Down | 480 ms | 72 ms | Yes | Down | 0 pt |
| 3 | Up | 224 ms | 65 ms | Yes | Up | 0 pt |
| 4 | Down | 184 ms | 45 ms | Yes | Down | 0 pt |
| 5 | Up | 135 ms | 54 ms | No | None | 889.31 pt |
| 6 | Down | 96 ms | 40 ms | No | None | 921.97 pt |

All six crossed the fast range. Steps 5 and 6 started moving before the 150 ms hold. Neither entered the filter or registered a direction. Both counted as completed by the physical travel rule, which accepts sufficient movement even if a hold was missed. Both remain failures for this end-to-end test. The pointer moved freely during those strokes. There were no volume writes, contact gaps, stale frames, filter timeouts or palm vetoes.

Across the revised main run and this supplement, the 24 completed slides include 11 slow, 6 medium and 7 fast. Correct recognition with no sampled drift occurred on 11/11 slow, 6/6 medium and 5/7 fast slides. Every measured speed includes at least two strokes in each direction. Coverage is complete for this small experiment. P0 remains open for early starts. A useful next experiment is to make the ready cue unmistakable and report pre-hold attempts separately while retaining their results, before changing the guard used to reject ordinary movements.

## Verification

[Build tests](build.txt) · [Source and binary hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper lifecycle checks](helper.txt)

Run `python3 Evidence/P0i/check.py path/to/speed-v2-report.json` from TrackpadLab. As in protocol 9, the maximum permitted drift for every completed slide is three points. At least two measured strokes per speed and direction are required for repeated speed coverage. A negative trial with any nonzero movement suppressed is flagged. Cursor samples may miss transient peaks.
