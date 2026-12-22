# Physical trackpad retest · 16 December 2026

## Protocol 2

The [hardware report](trial-1.json) was captured on the internal trackpad with Finder in front. The guide checked Finder's process identity, lab inactivity, the current contact, and requested movement direction. At release it requested a one-percentage-point reduction for a successful downward slide or baseline for an upward slide. The lab verified levels separately by reading back from the same unmuted audio route.

| Measure | Earlier guided run | Protocol 2 |
|---|---:|---:|
| Matched steps after retries | 8 / 8 | 8 / 8 |
| Background steps | 0 / 8 | 8 / 8 |
| Placement retries | 4 | 1 |
| Total retries | 4 | 4 |
| Verified physical volume writes | 0 | 6 |
| Maximum displacement on edge steps | 204 pt | 39.72 pt |
| Edge steps within 3 pt | Unavailable individually | 5 / 6 |

The audio baseline was verified at completion. The filter removed 701 attributed movements during the six edge slides, none on the two center controls. There were no timeouts or focus losses. No second-mouse safety claim is possible without testing one. The standalone CLI focus harness could not establish initial app activation. The [bundled native harness](focus-bundled.txt) verified initial activation and the handoff to Finder. The [build checks](build.txt) cover simulated input and device discovery.

The fifth edge step exceeded the 3 pt maximum. A zone cancellation and an observation of zero displacement during the recognizer's sliding phase suggest motion around the time of lift. The first report does not establish the exact timing.

## Protocol 3

The [updated build](build-v3.sha256) retains the entry rules and allows the already-recognized contact to arc within the edge strip until lift. A true exit cancels the attempt. Extra measurements distinguish pre-cue, post-cue and lift-prompt movement. The center-crossing task includes progress feedback. [Deterministic checks](build-v3.txt) include arc retention and exit. Run `python3 check.py trial-1.json` from this directory to see the original drift failure.

**Hardware outcome.** The [completed protocol 3 run](trial-2.json) finished at 11:23:48 IST. Finder remained the verified foreground target for all eight steps. All six edge strokes were recognized with zero sampled displacement, including the interval from the lift prompt to release. There were 669 attributed mouse movements filtered, no unknown or unmatched moves during eligible intervals, no timeouts and no focus losses. Both ordinary controls continued moving the pointer with zero filtered movement and zero volume changes. There were no placement retries. One retry occurred during the final center-to-edge control. The report does not identify its exact cause.

All six real output writes were individually verified. Three down/up pairs each lowered volume by one percentage point on lift and returned it to the starting level. Final baseline readback passed. This is a bounded discrete action experiment. It does not verify a continuous slider. The app remained open and the contact helper had exited when checked.

The [result checker](check.py) passed all seven checks on this run ([verification](verification.txt)). The previous guided run with zero background steps is a separate baseline. The earlier [permission retry](settings-focus.json) stopped at the focus check while the lab was inactive, with no scored steps or volume writes. After the user approved a scoped Accessibility reset and reauthorized the new build, the same binary was retained. Its sources, app and helper matched the recorded build hashes.

**Scope.** The three targeted changes passed this short physical trial on one built-in trackpad with Finder active. Repeatability in other apps, broader negative tests, an external mouse, sleep and wake and long runs remain unqualified. No formal P0 closure or production approval follows from this trial.

**Signing note.** The local app uses ad-hoc signing. Changing the executable can invalidate an earlier privacy grant even if System Settings shows an enabled switch. The macOS privacy service explicitly reported that the previous code requirement failed to match this rebuilt lab. No private signing entitlement is needed or requested. Keep the same binary during a test series. A future stable development signing identity is preferable for repeat builds.
