# FLOW 0.4.1 · Two turns

Build 6 · Local installation · 21 December 2026

## Partial movement check in 0.4.0

The old app displayed these five results after losing focus. This was an interrupted check on the Default right edge with Inward turn selected. It did not write a completed movement report.

| Prompt | Observed preview |
| --- | --- |
| Up | Missed. FLOW asked for more movement toward the center. |
| Down | Matched volume. |
| Point without a key | No match. |
| Point while holding a key | No match. |
| Two-finger scroll | No match. |
| Palm and drag | No results available. |

## Simplified guide

Test Gesture opens a [two-turn lesson](Small.png) for an active Inward turn side rule. It demonstrates the start and bend and highlights the current instruction. Press Start once. A matching upward turn advances on lift to the [downward turn](Down.png). A miss shows a [retry tip](Retry.png). [Completion](Done.png) stops capture. More options retains the previous seven movements and automatic comparison.

Only the latest completed lesson writes `turns-latest.json` in the local Practice folder. It contains completion time, edge, and the number of attempts in each direction. The earlier seven-step report is independent. The lesson permits retries, so finishing it does not measure first-attempt reliability or unintended activations.

## Verification

[Debug](debug.log) passed 145 tests and [release](release.log) passed 132. The [replay results](replay.log) for the previous 656 public files and 192 constructed cases were unchanged. The installed [build hashes](Build.sha256) matched and strict local signature verification passed. The screen examples above were rendered with simulated input. The [physical run](../Coach/README.md) subsequently completed both directions in five attempts.
