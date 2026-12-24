# FLOW 0.12.1 · Live gestures in Controls

Open Controls, turn on gestures and include sound to adjust volume. Leave Controls open or switch to another app. Close the menu before touching the edge.

With the default profile, start halfway along the right edge of the built-in trackpad. Use one finger and a light touch. Move left about 1 cm, slide up or down about 2 cm and lift. Watch the text under **Gestures on** for guidance. The distances are estimates because FLOW measures a fraction of the trackpad. Straight slides are ignored with this profile.

## What changed

- The input reader and action dispatcher now both accept the active Controls window. FLOW uses the profile displayed there. A focus change cancels an unfinished gesture even when both apps use the same profile.
- The welcome illustration now makes the bend within the recognizer's allowed range. Controls gives directions during contact and explains missed turns, clicks, key requirements and unavailable sound.
- Previously, any unparseable packet stopped the session. For an isolated damaged numbered frame, duplicate or single gap, FLOW clears the pending action and waits for a valid fresh lift. A second error within ten seconds, an invalid header or a larger gap stops the session. The helper never replays the cancelled action. Observation mode keeps strict validation.

## Checks

| Check | Result |
| --- | --- |
| Swift debug and optimized builds | 454 and 428 tests passed respectively |
| Process and pipe tests | A turn writes once on lift to a memory-only output. Straight slide, app change and missing frame at lift write nothing. The next fresh turn succeeds after a clean release. |
| Default profile, 656 public recordings under 13 modifier conditions | 8,528 replays, zero action proposals or previews |
| Transformed positive and extra-contact controls | 384 matches on lift, 384 extra contacts blocked |
| Offscreen default sessions | 148 intended matches, zero of 484 unintended matches, 384 interruptions blocked and 384 recoveries |
| Helper fixture | All four time limits and control-pipe closures passed |

The replay uses the single-profile configuration for new installs. The separate historical five-profile reference contains straight slides and still produces five proposals on the public corpus. The pipe tests use generated frames. They do not establish physical success rates, explain the exact original packet failure, or verify real audio, display or player changes.
