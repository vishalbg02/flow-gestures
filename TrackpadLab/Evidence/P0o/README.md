# P0o · Option timing in the native app

20 December 2026 · Two completed foreground runs on the built-in trackpad, at 14:37:41 and 14:38:31 UTC.

**Keep live control off.** A new Option press within 500 ms still let every fresh-key pointing movement through. Both rules scored the same completed contacts.

| Movement | Any Option hold | Fresh press required |
|---|---:|---:|
| Deliberate slides in the intended direction | 4/4 | 4/4 |
| Wrong direction on a deliberate slide | 0/4 | 0/4 |
| False detections while pointing with Option already held | 4/4 | 0/4 |
| False detections while pointing with a fresh press | 4/4 | 4/4 |
| Total false detections while pointing | 8/8 | 4/8 |

Both runs had identical scores. The first required two retries and the second three. No retry recorded a detection. The slide counts describe completed prompts after retries. The app had no audio or pointer dispatch connected for this test. The zero fields describe that configuration, without independent system monitoring.

Every held-key pointing movement was downward and every fresh-key pointing movement was upward. Key timing was part of the prompt eligibility check. These scripted contacts cannot establish everyday error rates, first-attempt reliability, or performance in other apps. The [next guide](../P0p/README.md) balances direction within each task and measures what happens after a preview opens.

## Recheck

From this directory run `shasum -a 256 -c evidence.sha256` and `python3 check.py | diff -u verdict.txt -`. The [audit](check.py) verifies order, timing labels, direction and both scores from the saved records. The reports contain no raw frames or timestamps for individual presses, so the audit cannot replay detection. The [previous build manifest](NativeBuild.sha256) identifies the app used before the guide changed.
