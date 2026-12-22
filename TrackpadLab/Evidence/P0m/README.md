# P0m · Hold + slide and paused pointing across apps

## Physical run · 18 December 2026

[Saved report](trial.json) · [Per-step results](verdict.txt) · [Evidence hashes](evidence.sha256)

**Keep P0 open.** The lab received and correctly recognized every intended slide while each target was frontmost. The same detector fired on every paused vertical pointing action. A 500 ms hold alone is unsuitable for controlling volume or suppressing pointer movement on this evidence.

| Frontmost app | Correct first try | False triggers | Vertical pointing | Diagonal pointing | Leftward pointing |
| --- | --- | --- | --- | --- | --- |
| Finder | 4/4 | 4/8 | 4/4 | 0/2 | 0/2 |
| Safari | 4/4 | 4/8 | 4/4 | 0/2 | 0/2 |
| TextEdit | 4/4 | 5/8 | 4/4 | 1/2 | 0/2 |
| Total | 12/12 | 13/24 | 12/12 | 1/6 | 0/6 |

The final three columns count false detections per requested pointing action. The 650 ms cue group produced seven false detections in 12 actions, and the 1,000 ms group produced six in 12. Both groups included six vertical movements and all six triggered in each. The first measured displacement on vertical pointing occurred 1,160–1,633 ms after touchdown. Cue times are minimum pauses, not actual movement times. TextEdit step 35 was a diagonal down-left movement classified as down. A single extra event does not establish a TextEdit-specific problem.

All 36 prompts completed in 155.1 seconds, ending at 08:02:44 IST. Median time from contact to intentional recognition was 1,072 ms, including reaction time. There were no wrong directions on intended slides, missed placements, skips, retries, focus losses, stale samples or contact gaps. The report counted 9,170 frames. Six were excluded while focus was unverified. All scored attempts had verified target frames. No volume writes or filtered movements occurred. The capture helper exited. The installed signature, build checksums, latest report and per-run copy were verified.

**Decision.** A longer pause does not resolve cases where the finger is already resting before a vertical cursor move. Prefer an explicit opt-in signal independent of finger travel, such as a configurable modifier held during the slide, for a future comparison. That would change the interaction and remains untested. This run does not establish a population error rate or justify enabling live control.

## Design

Protocol 14 checks the same 500 ms hold used in the [activation comparison](../P0l/README.md) on the built-in trackpad. The lab floats above Finder, Safari and TextEdit. It verifies that the target process is frontmost and the lab is inactive on a timer and on each accepted contact frame. A change interrupts the attempt and a fresh contact is required after focus returns. Frames without verified focus are counted separately. App verification concerns the frontmost process only. The test does not inspect window contents, open documents, or inject input.

Volume control and pointer filtering are off for the entire trial. Physical movement of the cursor is expected. Neither the amount of cursor drift with stabilization enabled nor audio response can be inferred from this trial. Start, Stop and Skip are in the guide, with a ten-minute limit. Only local summaries are saved.

Each app gets 12 prompts. Four deliberate slides use a green arrow when the 500 ms hold arms. Eight ordinary pointing actions use an independent blue cue, four at 650 ms and four at 1,000 ms. The test requests two vertical movements per direction, two diagonal movements toward the center and two leftward movements in each app. The recognizer is blind to the label and uses a 12% right strip, 6.5% post-hold vertical travel and the existing direction and palm rules throughout.

The guide measures motion onset at the first normalized displacement above 2.5%. Pointing before the requested pause is recorded as a retry. Completed pointing actions require the requested pause and a minimum distance in the requested direction. An intentional slide with adequate travel can count as a miss even when it starts early. In-zone retries preserve any prior detections. Misplaced starts are counted separately. First in-zone results exclude those starts. This is a deliberately difficult comparison. The fraction of pointing movements that trigger the detector is not an estimate of the daily false activation rate.

## Verification

[Build checks](build.txt) · [Build hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper lifecycle](helper.txt) · [Audit](check.py)

Run `python3 Evidence/P0m/check.py Evidence/P0m/trial.json` from TrackpadLab on an archived run. Audit checks cover sample validity, coverage, focus, disabled controls and report consistency. Detection accuracy and false activations are reported separately. The broader proposed P0 targets remain 29/30 intentional successes and zero false activations across 100 negative trials per app.
