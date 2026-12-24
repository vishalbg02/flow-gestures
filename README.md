# FLOW

*Make your Mac flow.*

FLOW is a native macOS menu-bar app for physical trackpad gestures. Assign an action to an edge, check which rule wins in each app, and rehearse a change before saving it. Quick Tools, application profiles, local snapshots and the practice guide work together in a SwiftUI and AppKit application.

**Development build.** The experimental input helper uses a private macOS framework. The current target is Apple silicon with a built-in trackpad. The build floor is macOS 15. Supported hardware and OS versions still require qualification.

## Build and check

Use a Mac with Xcode, Swift 6 and Python 3. From the project root run

```sh
swift test
./Scripts/build.sh
open .build/FLOW.app --args --gesture-check
```

The packaged app contains the helper, icon and artwork. Practice waits for Start. Sound controls and pointer stabilization stay off until explicitly enabled.

Choose **Gesture check → Everyday use test** or launch the packaged app with `--everyday` to open the guide. Start runs a 30-minute check during ordinary use of other apps. All actions stay off. The most recent full and partial reports appear separately on Gesture check.

Run `./Scripts/verify-local.sh` for replay, debug and optimized tests, native renders, packaging and a read-only device inventory. The first replay downloads pinned public recordings. The session checks run against factory defaults. Pass a local settings file as a single argument to also test saved rules without changing them. Misses, unintended matches, failed recoveries and a configuration with no testable actions fail the session check. Temporary data and test outputs stay under `.build/`. The [source inventory](Documentation/Native-Preview/Turn-0.4/Corpus/README.md) explains the limits of the recordings.

## Current preview

[FLOW 0.11.0](Documentation/Native-Preview/Studio-0.11.0/README.md) separates the active profile from the profile you’re previewing. Resize the sidebar or press **⌃⌘S** to hide it. Open **Check changes** in the editor to compare results across apps and adjust one assignment before saving.

<img src="Documentation/Native-Preview/Studio-0.11.0/OverviewPinned.png" alt="FLOW Overview with the pinned profile, last action and independent preview" width="820">

In **Settings → Quick Tools**, record a shortcut or select the part of a display edge that opens the picker. The picker appears near the pointer. Choose **Settings → Feedback** to move the level display to the top or bottom of the screen.

## Earlier previews

[FLOW 0.10.0](Documentation/Native-Preview/Readiness-0.10.0/README.md) brings the ribbon to the sidebar, setup and menu bar. Open **Controls → Review rules** to simulate the profiles that could run in your session. New installations use inward turns. Older saved gestures keep their original activation.

<img src="Documentation/Native-Preview/Readiness-0.10.0/ControlsFull.png" alt="FLOW Controls with the interactive trackpad map in a wide dark window" width="820">

Search **Profiles → Apps** by app, tool or assignment. In **Settings**, choose General, Feedback, Quick Tools, Updates or Recovery. Press **⌘K** to find individual tasks.

[FLOW 0.9.0](Documentation/Native-Preview/Recovery-0.9.0/README.md) adds numbered Flow Pad selection, missing-app repair in profile drafts, expected action comparisons for shared recipes and protection for manually repositioned windows. Use **Settings → Recovery → Review previous settings** to see a backup before applying it.

Choose **Quick Tools → Open live picker**. Press a number to highlight an item, then Return to open or review it. Escape cancels. Dragging and scrolling inside the pad only change the selection.

<img src="Documentation/Native-Preview/Recovery-0.9.0/QuickToolsChoices.png" alt="Numbered Quick Tools picker with an unavailable app keeping its original slot" width="350">

[FLOW 0.8.1](Documentation/Native-Preview/Access-0.8.1/README.md) adds task search, keyboard preview steps and a self-paced **Settings → Start VoiceOver check**. The full-screen button completed a real macOS Space transition in both directions. VoiceOver speech and extended physical use still need confirmation.

Press **⌘K** and try “help”, “right edge”, “voice over check” or “dark mode”. Search explains when a destination stops background gestures. The selected preview in Gestures supports arrow keys without changing system levels.

[FLOW 0.8.0](Documentation/Native-Preview/Controls-0.8.0/README.md) adds **Learn FLOW**, interactive slide and double-tap guides in the menu bar, a full-screen button beside Search and a larger trackpad preview. Both previous synthetic turn misses are covered by regression tests.

<img src="Documentation/Native-Preview/Controls-0.8.0/ControlsFull.png" alt="FLOW Controls in the wide layout" width="820">

[FLOW 0.7.0](Documentation/Native-Preview/Precision-0.7.0/README.md) aligns the on-screen preview with live level steps, separates precision slides from bottom taps and preserves inherited bindings on swap undo. Optional GitHub release checks start off. See the test report for simulated timing, real process handoffs and Homebrew upgrade results.

[FLOW 0.6.1](Documentation/Native-Preview/Setup-0.6.1/README.md) previews recommended turns during setup, flags apps that would lose exclusions and cancels pending level changes if pointer stabilization loses access. [Everyday use](Documentation/Native-Preview/Everyday-0.5.9/README.md) describes the separate passive check and its limits.

<img src="Documentation/Native-Preview/Setup-0.6.1/SetupTurns.png" alt="Preview a recommended right-edge turn without changing the volume" width="440">

<img src="Documentation/Native-Preview/Progress-0.5.4/MenuReady.png" alt="FLOW session review with six assignments and a warning on the top edge" width="340">

## Project guide

- [Source inventory and hardware status](Documentation/Planning/Source-Inventory.md), [contribution guide](CONTRIBUTING.md) and [private reporting](SECURITY.md)
- [Product plan](FLOW-PLAN.md) and [launch checklist](Documentation/Planning/Launch-Features.md)
- [Native app previews](Documentation/Native-Preview/README.md) and [physical gesture lab](TrackpadLab/README.md)
- [Developer ID staging](Documentation/Planning/Release-Preparation.md) and [Homebrew packaging](Documentation/Planning/Homebrew.md)

The planned release is [free source distribution](Documentation/Planning/Source-Release.md) with a Homebrew formula for local compilation. No App Store release is planned. The repository remains private pending license and public release review. Do not redistribute the ad hoc development app as a production binary.

Historical reports reference local evidence. Raw personal practice files, signing materials, machine logs and generated builds are intentionally excluded from Git. The checked-in tests use fixtures and the reports distinguish simulations from physical observations.
