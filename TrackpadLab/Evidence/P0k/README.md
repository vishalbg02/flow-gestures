# P0k · Pointing and edge gestures

## Physical run · 18 December 2026

**Keep P0 open.** Every rule that recognized any intended gesture also misclassified at least four pointing movements. No rule merits live pointer filtering yet.

[Completed report](trial.json) · [Audit and all 27 settings](verdict.txt) · [Earlier paused run](paused.json) · [Evidence hashes](evidence.sha256)

The completed run ended at 07:40:29 IST on macOS 27.2.1. It took 131.9 seconds, with 5,062 frames, no contact gaps or stale frames and all 30 prompts observed. Two retries involved one misplaced start and one early drag press. The drag retry triggered no rule. The separate run paused after eight steps on 17 December is excluded. The saved report matched the latest copy, the installed build matched its checksums and signature, and the contact helper had stopped. Audio and pointer filtering stayed off with zero writes or suppressed movements.

| Entry width | Minimum travel | Hold | Slides matched | Flicks matched | Pointing mistaken for a gesture |
| --- | --- | --- | --- | --- | --- |
| 12% | 6.5% | 150 ms (baseline) | 8/8 | 1/8 | 8/8 |
| 12% | 12% | 80 ms | 8/8 | 3/8 | 7/8 |
| 8% | 6.5% | 80 ms | 6/8 | 3/8 | 5/8 |
| 8% | 20% | 80 ms | 4/8 | 3/8 | 4/8 |
| 4% | All tested | All tested | 0/8 | 0/8 | 0/8 |

All 27 rules rejected the six other ordinary actions (rest, tap, sideways movement, drag, scroll and palm contact). None returned a wrong direction for an intended gesture. At 12% entry and 6.5% travel, shortening the hold to 80 ms recovered the two flicks crossing 2.5% displacement at 95 and 96 ms. Five flicks crossed before 80 ms. None crossed between 120 and 149 ms. The first immediate flick crossed at 424 ms. The 4% results reflect zero starts in that band. There were 23 starts in the 4–8% band and seven in the 8–12% band.

Steps 21 and 22 show why the rules struggled. A deliberate down slide and an ordinary downward pointer move both started in the 4–8% band and traveled 22% vertically. Every rule gave the same answer for both. This sample tests difficult overlaps on purpose. It cannot estimate the rate of unintended activations during everyday use or how a live filter would affect cursor drift.

**Recommendation.** Test a distinct activation cue such as an edge tap followed by a fresh slide, against single strokes and accidental repeated touches, with audio and pointer control still off. Preserve the single-stroke baseline. This alternative changes the interaction and has no physical validation yet.

## Design

Protocol 12 is a foreground observation on the built-in trackpad. It uses the same isolated contact reader and palm guard as protocol 11. The app opens no pointer filter and creates no audio controller for this test. The cursor is expected to move. The app saves summaries locally, without raw positions or contact-size traces. Each action begins in the outer 12% of the right edge, away from the top and bottom corners.

Each physical attempt is scored against 27 rules. A rule key such as `12-65-150` means a start in the outer 12% of width, vertical travel of 65 thousandths of height (6.5%) from the end of the hold and a 150 ms hold. This is the previous baseline, also run independently for consistency checks. The candidate widths are 4%, 8% and 12%, the travel thresholds are 6.5%, 12% and 20%, and the holds are 80, 120 and 150 ms. Only the initial width varies. Each rule retains the same 12% tracking corridor, direction tests, buttons, palm veto and release conditions. A start band records the narrowest qualifying width.

The 30 prompts cover six ordinary actions, eight everyday pointer moves, eight deliberate slides and eight flicks. Short and long pointing and sliding prompts use matching directions and requested lengths. The second pointing block asks for a pause. An accepted short movement must cover at least 8% of pad height and a long one at least 21%. There is no upper bound on short attempts. Compare actual distances as well as the requested ones. Two immediate flicks precede six brief-pause flicks with timing feedback. Start delay uses the first sampled vertical displacement above 2.5% of height. A hold must have armed before that displacement, so sample timing can affect boundary cases.

The action label comes from the prompt. Coverage depends on contact motion, independently of detection. Early valid movements count as observations even if every candidate misses. Misplaced starts have a separate aggregate count. In-zone retries, interruptions, skips and unconfirmed palm attempts remain visible. The last screen summarizes the baseline. The audit compares all rules on the same actions. This deliberately challenging mix cannot estimate the frequency of false activations in ordinary use.

## Verification

[Build and regression checks](build.txt) · [Build hashes](build.sha256) · [Signing requirement](signing.txt) · [Helper lifecycle](helper.txt) · [Audit](check.py)

Run `python3 Evidence/P0k/check.py Evidence/P0k/trial.json` from TrackpadLab on an archived report. Audit checks cover stream integrity, prompt coverage, passive mode and score consistency. Passing those checks does not establish acceptable recognition or pointer behavior.
