# Protocol 6 · Right-edge stress test

The prior [natural-use session](../P0d/README.md) included no eligible right-edge starts. This guide prompts ordinary actions in that zone, then checks deliberate slides. It uses the same Edge recognizer and built-in trackpad helper as the everyday run. The 12% right strip excludes the top and bottom 10% of the pad. A 150 ms hold makes a contact eligible for slide detection. The test runs with the lab in front. It cannot establish background performance in other applications.

## Results on 17 December 2026

The [hardware report](trial.json) finished at 20:01:06 IST after 269.37 seconds. The [independent checks](verdict.txt) passed for all 20 steps. The saved copy matched both the latest report and the run-specific file. The tested source and binary hashes matched the build manifest.

| Ordinary action | Completed | Reached 150 ms hold | Detected slides |
|---|---:|---:|---:|
| Tap | 3 | 0 | 0 |
| Rest | 3 | 3 | 0 |
| Sideways | 3 | 2 | 0 |
| Drag | 3 | 0 | 0 |
| Scroll | 3 | 3 | 0 |
| Palm prompt with additional contact | 3 | 3 | 0 |
| Total | 18 | 11 | 0 |

Both deliberate slides matched their requested directions. Eight retries included six missed initial placements and two attempts at the first scroll prompt with a drag event and no scroll event. Neither in-zone retry triggered a slide. No steps were skipped. The lab processed 11,031 frames with zero recorded stale frames or contact gaps, zero filtered pointer moves and zero volume writes. The helper stopped.

Eleven ordinary actions reached the hold threshold. The two sideways movements that reached it merit a specific pointer test. Filtering was disabled, so this run cannot show whether the pointer would hesitate before a sideways exit. A useful next check is to compare short in-zone sideways movements after a hold with filtering off and on, measuring pointer travel before the detector cancels. Keep volume disabled and count both movement lost and drift on deliberate slides. The current sample covers only the lab window and three repetitions per category.

## Design

The user starts once, keeps the lab in front and follows one prompt at a time. The guide waits for a full lift between attempts. Clicks, scrolling and pointer motion remain live. The test never opens a pointer tap or audio adapter. A local event monitor reads only left button, drag and non-momentum scroll events in the lab window. No raw event stream, app identities or touch histories are saved.

| Prompt | Evidence required for the step |
|---|---|
| Tap | A short contact of at most 350 ms with less than 5% travel on each axis |
| Rest | A second or longer with limited travel and no button press |
| Sideways | At least 13% of the pad width, mainly horizontal |
| Drag | A real drag event in the lab and at least 6% of pad width |
| Scroll | Multiple contacts and a local vertical scroll event |
| Palm | Edge fingertip followed by additional contact during a trial lasting at least 550 ms |
| Up and down | At least 10% vertical travel in the requested direction, with detection scored independently |

The palm prompt is a proxy. The helper reports contact count and cannot classify a palm. A sustained attempt with no additional contact is labeled unconfirmed. Retries and skipped prompts do not pass. Detections on retries stay visible in the report. Holds are counted separately because pointer stabilization could affect ordinary movement even without volume changes. A clean foreground sample cannot stand in for the larger P0 acceptance test.

## Verification

The [build log](build.txt), [binary and source hashes](build.sha256), [signing requirement](signing.txt) and [helper lifecycle checks](helper.txt) describe the tested build. The app uses the everyday helper deadline of 615 seconds and stops after 600 seconds or earlier on completion, stop, window close, sleep or session resignation. Run `python3 Evidence/P0e/check.py path/to/stress-report.json` from TrackpadLab for a separate audit of the recorded attempts.
