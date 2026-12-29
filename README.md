# FLOW

*Make your Mac flow.*

FLOW is a native macOS menu-bar app. Use the edges of your trackpad to adjust volume, screen and keyboard brightness, microphone level and screen warmth, control music, switch apps and desktops, arrange windows, press keys, run Apple Shortcuts or open your favorite tools. Give an app its own gestures or turn them off for that app.

**Development build.** The experimental input helper uses a private macOS framework. The current target is Apple silicon with a built-in trackpad. Magic Trackpad and external monitor support are new and have not been tested on real devices yet. The build floor is macOS 15. Supported hardware and OS versions still require qualification.

## Help and feedback

Choose **Help → FLOW Help & Feedback** for offline answers, or visit [FLOW on GitHub](https://github.com/vishalbg02/flow-macos) and choose Star. While the repository is private, the links require access.

Use GitHub Issues to [report a bug](https://github.com/vishalbg02/flow-macos/issues/new?template=bug.yml), [request a feature](https://github.com/vishalbg02/flow-macos/issues/new?template=feature.yml) or [ask for help](https://github.com/vishalbg02/flow-macos/issues/new?template=feedback.yml). Issues may become public. Keep private details out and follow [the security policy](SECURITY.md) for sensitive reports.

## Build and check

Use a Mac with Xcode, Swift 6 and Python 3. From the project root run

```sh
swift test
./Scripts/build.sh
open .build/FLOW.app
```

On first launch, select **Try right edge** to practice on your own trackpad without changing your Mac. Choose **Turn on gestures…** when ready. You can also select **Open Controls → Turn on gestures**. Include volume and mute for sound control. Close the menu and use your built-in trackpad in Controls or in another app. You can pause from the menu bar. FLOW keeps the pointer still during level slides. Turn this off under **Feel** in the menu bar.

To keep gestures active, choose **Keep running in menu bar** in Controls, click the red close button or press **⌘W**. Click the FLOW icon at the top of your screen and choose **Open FLOW** to reopen the window. **Quit FLOW** (**⌘Q** or the power button in the menu bar) asks first, then exits the app. If gestures were on, they turn on again the next time FLOW opens, including after a restart or a power cut. If FLOW closes unexpectedly twice in a row, gestures stay off until you turn them on. **Settings → General → Menu bar only** hides the Dock icon and is optional.

Most of FLOW needs no permission. Only gestures that press keys, zoom, undo, switch tabs or desktops, move windows, open Spotlight or lock the screen do, and FLOW never asks by itself. macOS 27.3 moved this permission. Click **Allow…** in Controls, then in **System Settings → Privacy & Security → System & App Protection Override** click **+**, choose FLOW under **Recently Requested**, choose **Override System Protections** and confirm. Choosing single apps is not enough. Earlier versions list FLOW under **Accessibility** or **Device Control and Data Access**.

macOS keeps the permission across updates when every build has the same signature. `Scripts/build.sh` signs with a certificate named “FLOW Local Signing” if your login keychain has one, or with the identity in `FLOW_SIGN_IDENTITY`. Other builds need permission again after each update.

To start FLOW automatically, leave **Open FLOW when I sign in** on the first time you turn on gestures in Controls, or use **Settings → General → Startup → Open at login**. FLOW then opens in the menu bar without a window. Turn off **Turn gestures back on** in the same place if you prefer to start gestures yourself.

If you see **Trackpad reconnected**, touch the pad and lift once. Then start a new gesture. FLOW discards interrupted movements and reconnects on its own if the trackpad stops, the helper falls behind or the Mac slept. A second problem within a minute stops gestures. Use **Controls → Turn on gestures** to start again. Gestures pause while your Mac is locked or asleep and return afterwards. Stopping or pausing them yourself keeps them off.

With the default profile, touch the middle of the **right edge** lightly with one finger. Move left about 1–2 cm, then turn up or down about 2 cm. Volume changes as you slide. Reverse direction to fine-tune the level and lift to finish. Use the **left edge** and move right first for brightness. A straight slide is ignored.

In **Settings → Feedback → Volume and brightness**, choose **Live** (default) or **On lift**. Live keeps the last applied level if the slide is interrupted. On lift lets you preview a change and applies it only when you finish. The timing also applies to slider drags and the floating volume strip. Practice never changes device levels.

**Hold Option** before touching the top or bottom edge. Take your time. Move about 1–2 cm toward the center, then slide left or right about 2 cm and lift. Keep Option down to repeat. For mute or playback, hold Option through two quick taps in a corner or at the bottom center. From 0.14.1, even older top and bottom turns accept Option for as long as it stays down. You still need two quick taps for playback. Timed rules for straight slides and other keys are unchanged.

**Easy mode**, at the top of Gestures and in Learn FLOW, replaces every turn with a plain slide that starts at the very edge, with no key to hold. It is easier to learn, but it can react when you point near an edge. Turn it off to get your earlier movements back. **Calibrate** measures a few comfortable slides and suggests a sensitivity.

In **Gestures**, an edge can set volume, screen brightness, keyboard brightness, the microphone level or screen warmth (Night Shift). It can also skip 15 seconds, switch apps, tabs or desktops, undo and redo, arrange the front window, zoom, press keys you record or run an Apple Shortcut. Double taps have nine places: the four corners, the middle of each edge and the center. The top, left, right and center ones always need a held key, so ordinary taps never set them off. A double tap can copy, paste, undo, open or close a tab, open Spotlight or your apps, minimize a window or make it full screen, keep the Mac awake, turn the display off, mute the sound or microphone, open Mission Control, show app windows or the desktop, take a screenshot or lock the screen. Zoom, keys, desktops, windows and the lock screen need permission in System Settings. FLOW asks before a gesture runs a Shortcut for the first time and remembers the answer only on this Mac. Remove approvals in **Settings → Quick Tools**. Some players ignore 15-second skips.

**Profiles** has presets for study, browsing, development, presenting, video editing and media. Each one opens as a draft to review.

Brightness follows the display under the pointer. Other monitors than Apple’s need **Settings → General → External monitor brightness**, which is experimental and off by default.

Starting in [0.12.1](Documentation/Native-Preview/Controls-0.12.1/README.md), Controls uses the profile shown and gives live guidance. Switching apps during a gesture cancels it. Other FLOW pages and open menus or sheets do not accept gestures while they have focus.

Run `./Scripts/verify-local.sh` for replay, debug and optimized tests, native renders, packaging and a read-only device inventory. The first replay downloads pinned public recordings. The session checks run against factory defaults. Pass a local settings file as a single argument to also test saved rules without changing them. Misses, unintended matches, failed recoveries and a configuration with no testable actions fail the session check. Temporary data and test outputs stay under `.build/`. The [source inventory](Documentation/Native-Preview/Turn-0.4/Corpus/README.md) explains the limits of the recordings.

## Current interface

FLOW 0.20.1 puts everyday settings in the menu bar. **Controls** has levels, playback and Quick Tools. **Gestures** shows your trackpad: click an edge or corner to choose what it does, or swap the sides. **Feel** sets slide speed, Easy slides and the other settings you change by touch. **Haptics** sets how firmly the trackpad taps back: Off, Light, Medium or Strong.

Slides respond sooner and follow your finger. With Easy slides, levels start after about 3 mm and move in 1% steps. Haptic ticks sit at every 5%, with a stronger one at each end. Easy slides start in the outer 7 mm of every edge, and other actions need about 9 mm at the sides or 12.5 mm at the top and bottom. A slide may start in a corner unless a double tap there uses the same keys. In a computer model of ordinary pointing, 5.5% of strokes start an Easy slide by accident. The modeled turns had none.

Run only one trackpad edge app at a time. Two apps react to the same touch and change the level against each other.

FLOW 0.17.0 uses one palette from its mark: the logo's blues, neutrals tinted with the same blue and gold for brightness. Large blocks share a slanted seam, and there are no gradients. Volume and brightness are now blocks you can drag anywhere on. Each page says what it is for, and every movement is shown as numbered steps. See the [visual style](Documentation/Planning/Visual-Style.md).

If Shift + Option is on in **Settings → Feedback → Accuracy**, holding both keys moves the level at half speed. Opening a new copy of FLOW closes an older one, so you see only one menu bar icon.

<img src="Documentation/Native-Preview/Ribbon-0.17.0/ControlsLight.png" alt="FLOW Controls in light mode with gestures on" width="820">

<img src="Documentation/Native-Preview/Ribbon-0.17.0/GesturesDark.png" alt="FLOW Gestures in dark mode with numbered steps" width="820">

<img src="Documentation/Native-Preview/Ribbon-0.17.0/LevelDisplay.png" alt="Volume, brightness and message displays in FLOW" width="820">

FLOW 0.14.1 adds **?** beside the page title and in Learn FLOW. Open it for a quick explanation of the current page or Settings section. Hover over a control for a tip. In **Profiles**, add an app to change its gestures and Quick Tools while keeping the rest of your setup. The Media preset now uses held Option turns on the top and bottom edges.

FLOW 0.14.0 makes level adjustments live by default. **Settings → Feedback** also lets you try **Light**, **Medium** or **Strong** haptics. Taps come straight from the built-in trackpad’s motor, one as a slide starts and at every 5%, and one when any other gesture is ready or done. Strong adds a second tap at the end of a level and when a gesture succeeds. Existing explicit choices are preserved.

[FLOW 0.13.1](Documentation/Native-Preview/Hold-0.13.1/README.md) adds an optional walkthrough of the actual app pages. Use **Back**, **Next** or **Skip tour** after the welcome lesson. Reopen **App tour** from Controls at any time. When practicing with a held key, the on-screen key shows a checkmark while FLOW detects it. Haptics mark turns, level changes, the first tap in a pair and a successful finish.

[FLOW 0.13.0](Documentation/Native-Preview/Learn-0.13.0/README.md) adds six guided lessons, a compact menu and direct access to practice from Controls and Gestures. Click **Learn FLOW** to return to the lessons. Practice uses the active profile and keeps system actions off. On supported trackpads, haptics mark the turn and confirm successful practice. Use **Settings → Feedback** to choose a feedback pattern.

<img src="Documentation/Native-Preview/Learn-0.13.0/SetupTurnsLight.png" alt="Learn FLOW with interactive trackpad practice" width="720">

## Earlier previews

[FLOW 0.12.0](Documentation/Native-Preview/Personal-0.12.0/README.md) starts with a single default profile. Controls, Gestures, Profiles, Quick Tools and Settings are the five places to manage FLOW. The packaged app has no entry points for lab trials or synthetic input. The development scripts and prior research remain in the repository.

<img src="Documentation/Native-Preview/Personal-0.12.0/SetupClean.png" alt="FLOW showing how to use the right edge of a trackpad" width="820">

[FLOW 0.11.0](Documentation/Native-Preview/Studio-0.11.0/README.md) separates the active profile from the profile you’re previewing. Resize the sidebar or press **⌃⌘S** to hide it. Open **Check changes** in the editor to compare results across apps and adjust one assignment before saving.

<img src="Documentation/Native-Preview/Studio-0.11.0/OverviewPinned.png" alt="FLOW Overview with the pinned profile, last action and independent preview" width="820">

In **Settings → Quick Tools**, record a shortcut or select the part of a display edge that opens the picker. The picker appears near the pointer. Choose **Settings → Feedback** to move the level display to the top or bottom of the screen.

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
