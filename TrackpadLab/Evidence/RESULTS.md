# FLOW Trackpad Lab · P0 results

**16 December 2026 · Mac17,3, Apple silicon · macOS 27.2.1 (26B131) · SDK 27.3 · Swift 6.4.4**

**Decision — keep P0 open.** The private framework delivers contact data while another app is active. The native preview is available for practice. Keep live physical-edge actions disabled while pointing still triggers gestures.

**Protocol 18 · 20 December 2026** — the [self-paced guide](P0q/README.md) recorded four correct slide confirmations and two confirmed previews on four pointing steps. Seven retries produced no detections. Stop repeating this guide. The [inward turn comparison](../../Documentation/Native-Preview/Inward-Turn/README.md) is an optional preview, with synthetic coverage only.

**Protocol 17 · 20 December 2026** — the [timed confirmation guide](P0p/README.md) detected 4/4 slides in the right direction. Three previews expired and one was interrupted. The tester reported too little reading time and made no confirmation attempts. Both fresh-key pointing actions opened previews. Neither held-key pointing action did. There was one retry without a detection.

**Protocol 16 · 20 December 2026** — the [native Option comparison](P0o/README.md) matched 4/4 completed slides across two runs. Requiring a fresh press reduced false detections from 8/8 to 4/8 on the same pointing actions. All four fresh-key pointing actions still triggered. Five retries recorded zero detections.

**Protocol 15 · 20 December 2026** — the [Option + slide test](P0n/README.md) recognized 12/12 deliberate slides in Finder, Safari and TextEdit with zero wrong directions. All six Option-held vertical pointing actions also fired. The other 18 controls produced zero false activations. No volume writes or pointer filtering occurred. Travel alone cannot separate the observed movements. See the [SlideSense review and proposed next test](../../Documentation/Planning/SlideSense-Comparison.md).

**Protocol 14 · 18 December 2026** — the [cross-app hold test](P0m/README.md) verified Finder, Safari and TextEdit. The 500 ms hold recognized 12/12 deliberate slides on the first attempt and falsely triggered on 13/24 paused pointing actions, including every vertical one. No volume writes, filtered movements or focus losses occurred. Hold alone is unsuitable for live control. Keep P0 open.

**Protocol 13 · 18 December 2026** — the [activation comparison](P0l/README.md) completed 32 prompts with volume and pointer filtering off. Hold + slide matched 6/6 with one false activation in 14 controls, tap + slide matched 5/6 after retries with two false activations, and single slide matched 4/6 with three false activations. The strongest method still misread a paused pointer move. One ineligible first tap lacked inter-touch timing. Keep P0 open.

**Protocol 12 · 18 December 2026** — the [passive comparison](P0k/README.md) completed 30 steps. The baseline matched 9/16 intended gestures and falsely recognized all eight pointing movements. Of 27 rules, the most sensitive matched 11/16, with at least seven false activations. The lowest false count among rules detecting any gestures was four. No start fell within the outer 4%. Audio and pointer filtering stayed off. Test a distinct activation cue before enabling live control again.

**Protocol 11 · 17 December 2026** — the [hold comparison](P0j/README.md) tied at 80, 120 and 150 ms. All 12 intended slides matched with zero sampled drift. Three of 21 ordinary actions triggered slides, all during upward pointing from the edge. Those three lost 54 nonzero pointer events. Each setting produced the same detections when scored on identical contacts. No observed slide tested a movement start between the hold thresholds. P0 remains open.

**Protocol 10 · 17 December 2026** — the [speed and palm retest](P0i/README.md) recognized 18 of 18 completed slides after retries with zero sampled drift. The ten ordinary checks, including three palm prompts, produced no false slide or filtered nonzero movement. The [supplement](P0i/fast/verdict.txt) added six fast flicks. Four were recognized with zero sampled drift. Two began moving before the 150 ms hold and went unrecognized with free pointer movement. Across both runs 22 of 24 completed strokes matched and stayed within three points. Speed coverage passed. Early starts remain open.

**Protocol 9 · 17 December 2026** — the [first speed run](P0h/README.md) completed 28 steps. All three palm prompts were rejected on extra contact. Seven of 18 deliberate slides stayed within three points. Four were measured slow and fourteen medium. [Protocol 10](P0i/README.md) changes early filtering and adds timing feedback for a separate retest.

**Protocol 8 · 17 December 2026** — the [direction-aware run](P0g/README.md) recognized both controls with no false slides on 18 ordinary actions. Sideways movement and drags passed through, but one palm prompt lost movement and the downward slide drifted 132.69 points. Keep P0 open.

**Protocol 7 · 17 December 2026** — the [stabilized stress run](P0f/README.md) completed 20 steps with audio disabled. Both deliberate slides had zero sampled drift, but all three sideways strokes and the first drag lost pointer movement. The first drag also registered a downward slide. Pointer coexistence remains unresolved.

**Protocol 6 · 17 December 2026** — the [guided right-edge stress test](P0e/README.md) recorded no unintended slides across 18 observed edge actions and recognized both deliberate slides. Eleven actions reached the hold threshold. The separate question of pointer interference during ordinary movements remains open.

**Protocol 5** — the [ten-minute everyday observation](P0d/README.md) recorded 709 contact episodes and zero would-be slides. Six contacts reached the strip from outside. No eligible contact started inside the strip, so direct edge-start coverage remains open.

**Protocol 4** — the [three-app physical run and permission test](P0c/README.md) verified movement-driven audio, foreground focus, pointer stability, short ordinary-use controls and permission retention after a signed rebuild. Physical mouse and sleep checks were skipped.

**Follow-up** — the [P0b physical retest](P0b/README.md) supersedes the earlier restrictions on pointer and audio tests below. The latest guided build verified all eight steps in the background with Finder active, six bounded audio writes and zero sampled edge drift. The earlier reports remain intact as baseline evidence.

## Physical activity on the internal trackpad

| Initial meter-only trial | Total callback frames | Single-contact frames | Of those, in background | Multiple-contact frames | Edge candidates | Up / down | Background slides | Max drift / after recognition |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [5% direct](trial-01.json) | 1,756 | 1,363 | 100 | 328 | 1 | 1 / 0 | 0 | 3 / 3 pt |
| [8% direct](trial-02.json) | 3,394 | 2,743 | 1,043 | 497 | 4 | 1 / 1 | 0 | 18 / 10 pt |

Both trials lasted two minutes. The user confirmed they had not intentionally performed any edge slides during these two runs. **All three recognitions were accidental.** No volume action was connected to these trials. There was no labeled denominator for intended gestures, so these observations cannot establish a recognition percentage or comparative superiority of either strip width. The second run exceeded the 3 pt target. A zero drift value without a recognized slide cannot count as success.

The private helper produced 1,143 single-contact frames with the lab inactive across the first two runs. The public generic gesture monitor counted zero global events and 1,320 and 1,297 local events respectively. This comparison only covers the monitor and contexts exercised. It cannot establish that all possible public API routes fail.

## Guarded experiment

The next build required a 150 ms hold. The [completed 8% trial](guided-2026-12-16T045756Z.json) collected 8,481 background single-contact frames and 52 fresh contact sequences overall. It had **zero edge starts**. The user attempted several slides without seeing the green indicator. This was a failure to enter the candidate state, before the hold condition. An earlier interrupted attempt also showed no edge starts. The [partial snapshot](partial-guided-045600.json) is a checkpoint of the completed 8% session and must not be added to its totals.

The next build added a starting-position ring, farthest horizontal reach, corner and strip diagnostics and a 12% default. These builds changed over the course of the lab. The JSON files are observations of each configuration, not a controlled A/B comparison.

### 12% calibration result

[Complete two-minute report](calibration.json) · [Earlier checkpoint of the same run](calibration-in-progress.json)

The new view verified horizontal reach to 99%. There were 6,729 callback frames, including 6,477 active single-contact frames with the lab inactive and 5,913 of those in the right strip. The 43 fresh contact sequences broke down into nine outside starts, four corner starts and **30 candidates**. All 30 candidates began with another app active. The recognizer recorded **12 upward initiations and zero downward initiations**. It reported 17 early movements, one short contact, two exits from the zone and zero stale frames. Some cancellations occurred after initial recognition. The recognizer counts the first direction only, even if the user later reverses the meter without lifting. Candidate count is not an attempt count.

The user confirmed that **only upward starts** were attempted in this calibration run. The zero downward count does not indicate downward failure. [Separate direction replay](direction.txt) passed 36 synthetic downward and 36 synthetic upward tracks through the same 12% hold recognizer. Physical downward direction still needs a labeled test.

Maximum sampled pointer displacement reached **184 pt from the initial contact and 182 pt from recognition**. These are distances from different origins. Ordinary pointer motion remains enabled. This exceeds the 3 pt target in this configuration. There were zero audio writes. The two-minute timeout stopped the source. This is evidence of physical edge detection while in the background, not yet an end-to-end volume controller.

## Independent checks

- Four one-second private framework probes found one built-in device. Device start and stop returned zero and the running check was true. They reported no contacts in these short idle intervals.
- [Build and replay](build.txt) — `./build.sh` passed all 16 synthetic tests and local ad-hoc signature verification. Scenarios include drift out of the zone, cancellation, contact changes, the hold requirement and audio bounds.
- [Helper lifecycle](lifecycle.txt) and [final rerun](lifecycle-final.txt) — `python3 Tests/Lifecycle.py` verified stop, parent pipe closure and restart. Exit observation times include process teardown and Python polling. These are not measurements of pointer restoration latency.
- [Audio](audio-check.txt) — with explicit user approval, `.build/audio-check --attenuate-and-restore` fed a **synthetic** slide through the real output adapter. A one-point decrease and restoration to the initial level were both confirmed by readback within 0.2 percentage points. A user-driven physical slide controlling volume has not been established.
- The native app and its controls were inspected in the running UI. No system permission changes, pointer filtering, input injection or release signing were performed. Real input goes only to the meter unless the volume option is explicitly selected.

## One-click guided protocol

[Guided build checks](guided-build.txt) passed the original recognizer checks, bidirectional synthetic samples and all eight guided steps with interruptions. A completed step is a prompted movement accepted by the guide, which uses contact information from the same device as the recognizer. Retries are separate and must be considered alongside completed steps. This protocol helps establish intent without assigning a label to every unrelated touch. A high score after retries is not an unbiased estimate of natural-use accuracy. Earlier calibration measurements refer to the earlier manual build recorded in tested-build.sha256.

### Physical guided runs · 16 December 2026

The [first run](guided-2026-12-16T053736Z.json) stopped at 11:07:36 IST after one completed upward step and six retries. It is excluded from the completed run's scores.

The [second run](guided-2026-12-16T053902Z.json) finished at 11:09:02 IST. With a 12% strip and a 150 ms hold, the recognizer matched three upward and three downward prompts. Both center movement and crossing into the strip from the center correctly produced no action. All eight steps matched after four placement retries. There were no early retries, interruptions, stale frames or volume writes. The guided build and sources matched [the recorded checksums](guided-build.sha256).

**P0 remains open.** Both runs recorded zero background steps and zero background single-contact frames. The guide's attempt to yield focus did not establish a background test. The prior manual calibration provides separate evidence for upward starts only. The completed guided run reached 204 pt maximum displacement from contact start and 185 pt from recognition, exceeding the proposed 3 pt target. The report contains maxima over recognized motion, including any subsequently cancelled gestures, without per-step attribution. The next test should verify background status before prompting, then measure per-step displacement and direction across apps. No fresh test was launched during this review.

## Outstanding work

Qualify a repeatable physical slide with correct direction in the foreground and background. Compare deliberate and ordinary touches separately. Check cursor displacement with real intended slides, cross-app switching, sleep/wake, drag safety, a second mouse and external hardware. The current lab can suppress identified trackpad movement in guided and stabilized stress modes. The SDK's NSEvent.deviceID is documented for tablet-related events and cannot be assumed to identify ordinary mouse motion. Do not introduce a global freeze based only on timing.

A full 30 positive and 100 negative trials per app, device qualification, permission revocation, signing for distribution and notarization remain open. No production application was started.
