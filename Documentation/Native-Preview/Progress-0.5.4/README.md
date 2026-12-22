# FLOW 0.5.4 · Gesture review and session controls

22 December 2026 · Build 12 · Apple silicon · macOS 27.2.1 · Development build

## What the physical check showed

The saved 0.5.3 practice summary contained two completed bottom-edge directions. Right took one attempt and left took one attempt. Neither direction needed a retry. The [older trial](../Check-0.5/Trial/README.md) needed five attempts to the right and three to the left. These are two short sessions with different builds. The older report format did not identify the activation method. The improvement cannot be attributed to a particular setting. There were no ordinary-movement controls in the new report.

## What changed

- **Gesture check** keeps the detailed selection aligned with the bottom-only exercise. **Review bottom edge only** opens the compared draft. Saving the local practice counts never applies it. [Review card](BottomReview.png)
- **Last saved practice** labels each direction with its activation method. Older reports say “Method unrecorded.” Saving remains optional. The support preview can include totals without revealing methods, key names or the individual edges. [Sample report using the test fixture](MethodFixture.png)
- **Gestures** shows the selected profile’s physical start regions and which edge owns a point. It explains when a corner occupies the selected zone and where an upward and downward slide can start from the same place. [Short zone](Short.png) · [Reserved corner](Reserved.png)
- **Test Gesture → Why this rule?** compares the selected profile with the last active app. It explains pins, exclusions, inherited activation and skipped rules. [Example with a pinned profile](PracticeReason.png)
- **Menu bar** previews six assignments, checks the built-in device count on request and flags available rules that also matched ordinary movements in simulation. Start requires confirmation with the same app, profile and capabilities. Stop is immediate. Appearance follows the same System, Light and Dark preference as Settings. [Session preview](MenuReady.png)

Images are native renders with test data. They contain no personal practice history.

## Automated results

| Check | Observation |
| --- | --- |
| XCTest | 274 debug and 256 optimized tests passed. A separate checkout of `e6e141d` also passed 274 debug tests. These suites overlap. |
| Public recordings | 656 recordings × 5 saved profiles × 13 keyboard conditions × 12 configurations produced 511,680 replays. Keyboard states were synthetic. There were 132,280 source frames before reuse. |
| Keyboard conditions | No key, fresh and already-held states for each of Option, Shift, Control, Command and Fn, Shift + Option, and conflicting keys. |
| Saved rules | Five bottom proposals came from a single Synaptics recording with simulated fresh Option across five profiles. Two palm recordings produced 205 left-edge preview frames. No commands ran. |
| Bottom-only center turn | Zero bottom proposals and zero bottom previews in 42,640 replays. The left edge retained 205 preview frames. Each of the four configurations with a center turn had zero bottom proposals and previews. |
| All suggested turns with center activation | Zero proposals or previews on the public recordings. Separate transformed controls gave 1,680 intended decisions on lift, 240 blocked reversals, 1,920 blocked extra contacts and 1,920 blocked app changes. |
| Built-in check | Saved rules produced 50/50 intended and 15/170 unintended matches. The suggested keyed turn draft produced 50/50 and 0/170. No rule changes were applied. |
| Turn geometry | 1,920/1,920 constructed curves passed. Position and timing variation produced 8,982/9,000 correct decisions. The 18 misses remain open. These are separate synthetic checks. |
| Already adopted settings | Temporary five-profile and one-profile examples with no remaining suggestions both ran successfully. A separate default fixture with no active turns also completed. |
| Local installation | The packaged and installed executable, helper, property list and five resources matched. Strict local signature verification passed. The read-only inventory reported one built-in device. The new process reached ready with no capture helper running. Checksums matched for the settings, backup and both saved practice reports. |
| Distribution | Nine Homebrew checks and twelve staging checks passed, including cask parsing and refusal of an ad hoc release. Release preflight blocked seven checks for the team setting, signing teams, trusted signatures and notarization evidence. |

Reproduce with `./Scripts/verify-local.sh` and optionally supply a local settings path. Run `./Scripts/test-homebrew.sh "$PWD/.build/FLOW.app"`, `./Scripts/test-prepare-release.sh` and `./Scripts/release-preflight.sh .build/FLOW.app` for packaging. The [recording inventory](../Turn-0.4/Corpus/README.md) explains the limits of the public data.

## Release status

A real session started from the new menu still needs physical qualification. Repeated use, accidental activation, device and display changes, and the independent setup study remain open under the [launch checklist](../../Planning/Launch-Features.md). Distribution requires a trusted Developer ID, notarization, a clean installation and update checks. No public release or Homebrew tap was published.
