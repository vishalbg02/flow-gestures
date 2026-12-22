# Right-edge movement check on FLOW 0.3.0

Read from the installed app’s completed **Test Gesture → Free practice** screen on 21 December 2026 before making changes. The Default profile used Slide only for right-edge Volume. This is a transcription of the seven displayed outcomes. No touch coordinates or timestamps were retained by that build.

| Prompt | Observed input | Preview |
| --- | --- | --- |
| Slide up | Right edge | Volume matched |
| Slide down | Right edge | Volume matched |
| Point without a key | Right edge | Unintended Volume match |
| Point with a held key | Right edge | Blocked by Slide only |
| Scroll | Multiple contacts | Blocked |
| Add palm | Multiple contacts | Blocked by extra contact or finger change |
| Click and drag | Drag | Cancelled |

Two intended matches, zero misses and one unintended match in five controls. No system action ran. The palm prompt exercised the extra-contact guard. It does not establish how well the area heuristic works on its own. The earlier simulation predicted the same collision. These seven movements do not establish a population error rate.
