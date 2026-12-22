# FLOW 0.5.2 · Practice results and selected changes

21 December 2026 · Build 10 · [Earlier 0.5.1 evidence](../README.md) · [Launch checklist](../../../Planning/Launch-Features.md)

## Physical practice in 0.5.1

[Validated aggregate counts](physical.log) cover the three suggested edges. All six directions were eventually recognized. One worked on its first attempt. There were 15 attempts overall. Each of the six counts equals one success plus its recorded retry reasons.

| Edge | First direction | Second direction | Retries |
| --- | --- | --- | --- |
| Left | Up in 2 tries | Down in 1 try | One start outside the edge |
| Bottom | Right in 5 tries | Left in 3 tries | Four modifier issues and two movements too far inward |
| Top | Right in 2 tries | Left in 2 tries | One modifier issue and one extra contact |

The previous build grouped several modifier failures together. This report cannot tell us whether a press came too early, was missing, changed during contact or used another key. No timing or coordinate history was collected. The right edge and ordinary pointing were outside this trial. These counts cannot estimate an activation rate during everyday use.

## Changes in 0.5.2

* **Gesture check** displays the [last saved practice](Draft-results.png) including retries by direction. Each suggested edge can be selected separately. The app rechecks the selected combination across all profiles before offering a trial or review. No suggested change is applied automatically.
* **Practice** separates missing, stale and changed key states from other modifier issues. The [guide](Draft-bottom.png) shows the bend, stops its example animation at Start, prioritizes a fresh press over an old retry message and requires a new press after lift. The 500 ms window and the inward distance limits stay in place.
* **Profile import** offers [Choose apps](ProfileSelection.png). Review selected app rules while retaining local defaults, exclusions and other profiles.
* **Quick Tools** adds a [manual run](WorkflowApproval.png) for locally created workflows. Each tool requires selection and confirmation. The app rechecks the source app, exclusions, pin, configuration and destination, then pauses before moving on. Imported recipes stay in preview. Non-tool steps can be skipped. No real tool was launched in the test suite.
* **Diagnostics** adds a [report preview](SupportPreview.png). The JSON uses a fixed set of status fields. Practice totals are opt-in. The app writes only after the user chooses a destination. The tests exercise field filtering and rendering. The native save dialog still needs an interactive check.

## Automated evidence

[Replay across profiles](routes.log) covers eight configurations with 656 recordings each, five profiles and two simulated key conditions. Each row represents 6,560 replays. These 52,480 combinations reuse the same recordings. The [source inventory](../../Turn-0.4/Corpus/README.md) describes limitations, including the absence of labeled physical turns. Simulated commands never reached the operating system.

| Suggested Default changes | Proposed actions | Level preview frames |
| --- | ---: | ---: |
| None | 5 | 205 |
| Left | 5 | 0 |
| Bottom | 0 | 205 |
| Top | 5 | 205 |
| Left and bottom | 0 | 0 |
| Left and top | 5 | 0 |
| Bottom and top | 0 | 205 |
| All three | 0 | 0 |

The proposals came from one Synaptics file and the preview frames came from two ChromiumOS palm recordings. A fresh Option press was simulated. In the separate [built-in example check](audit.log), the full draft retained 50 intended matches and removed 15 unintended matches. On the [jittered curves](comparison.log), both builds matched 8,982 of 9,000. This update primarily changes guidance and diagnosis. A better physical first-attempt result remains unverified.

[Debug suite](debug.log) · [Release suite](release.log) · [Local package](package.log) · [Installation checks](installed.log) · [Bundle hashes](Build.sha256) · [Release preflight](preflight.log)

The local package uses ad hoc signing. Developer ID, notarization and independent hardware qualification remain outstanding. No permissions were reset. No build was published.
