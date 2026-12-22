# Everyday trackpad observation · Protocol 5

The app measures how often the existing guarded right-edge recognizer would activate during natural use. The user is asked to go back to work, use the built-in trackpad, and avoid deliberate edge gestures. It is an observation-only run with a fixed ten-minute duration and a two-second settling period. It does not change volume, suppress mouse events, switch applications or need Accessibility permission. The local reports contain aggregate counts. App names, device IDs, document content, individual touch locations and input event histories are excluded.

## Hardware results

The [ten-minute trial](trial.json) ended on 16 December 2026 at 11:51:59 IST. The [independent checks](verdict.txt) confirmed the duration, observation-only configuration, consistency and absence of detected slides. Coverage was limited by zero qualifying right-edge starts. The helper exited after the trial.

| Observation | Count |
|---|---:|
| Episodes | 709 |
| Started in background | 652 |
| Multi-finger episodes | 328 |
| Minutes with contact | 10 of 10 |
| Estimated seconds with contact | 181.18 |
| Frames processed | 26,542 |
| Stale frames / contact gaps detected | 0 / 0 |
| Crossings into the right strip from outside | 6 |
| Qualifying starts in the right strip | 0 |
| Holds / would-be slide activations | 0 / 0 |
| Audio writes / filtered pointer moves | 0 / 0 |

None of the six inward crossings triggered the recognizer. This run provides no direct evidence about accidental activation from a contact that starts inside the right strip. It also does not measure the effects of suppressing motion during ordinary work. The next useful test is a labeled series of ordinary actions starting near the edge, such as resting, tapping, moving horizontally, dragging, and adding another finger.

[Process samples](resources.json) covered approximately the last 581 seconds. The app and helper consumed about 18.31 CPU seconds combined over the sampled interval, approximately 3.2% of one core. Their individual peak sampled resident sizes were about 94.2 MiB and 6.2 MiB. These are local development measurements with the lab UI present, without an idle baseline or energy measurements.

## Definitions and limits

- An episode starts with a contact and ends at full lift. Adding fingers during a contact counts as one multi-finger episode. Button episodes refer to a pressed button sampled during a contact. These counters can overlap.
- A background episode begins while the lab is inactive. A minute counts as active if it contains any contact. Contact duration sums consecutive samples at most 100 ms apart. It excludes idle time and time across gaps.
- Entry from outside means a contact started outside the 12% right strip and reached it later. Starting inside the strip and away from corners can arm the recognizer. A hold requires 150 ms of limited movement. An activation requires subsequent vertical travel. Either direction counts. A hold without an activation can still indicate a risk of pointer interference if filtering were enabled.
- For this exploratory run, the activity target is at least 100 episodes including 50 background episodes and 10 multi-finger episodes, contact in at least 6 of 10 minutes, and at least one natural edge start. This threshold is a coverage check chosen for this session. It is separate from the planned 100 labeled negatives per application.
- The [checker](check.py) reports early termination, missing coverage, any stale sample or gap, and any would-be activation separately. Detector output cannot verify the user's intent. An idle or low-exposure run is inconclusive even with zero detections.

## Reproducibility

The [build tests](build.txt), [source and binary hashes](build.sha256), [signing requirement](signing.txt) and [helper lifecycle test](helper.txt) apply to this build. The sensor helper now has separate watchdog limits of 123 seconds for manual mode, 315 for guided slides and 615 for everyday observation. The app normally stops it first. Its lifetime is also bounded by parent pipe closure. No scheduled background agent is installed.
