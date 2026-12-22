# FLOW 0.8.1 · Keyboard and accessibility

Build 22 · Apple silicon · macOS 27.2.1 · Private development build

## Using FLOW

Press **⌘K** and search for a task. Try “help”, “set up”, “dark mode”, “exclude apps” or “right edge”. Arrow keys move the highlight. Return opens that result. If the result disappears, select another before pressing Return. FLOW warns when opening a page will stop live gestures.

Select **Gestures**, click the preview pad and use the arrow keys. Standard levels move in sixteenths and precise levels in sixty-fourths. Quick Tools moves one item at a time. The tracks preview moves between Previous, Now playing and Next. No app launches or system level changes are needed.

## VoiceOver walkthrough

Choose **Settings → Start VoiceOver check** or search for “voice over check”. If live gestures are running, the card offers to stop them first. Opening Settings alone keeps the current session. Starting live gestures again discards the walkthrough.

<img src="Settings.png" width="680" alt="Compact light Settings window with Start VoiceOver check at the top">

Follow the in-app instructions at your own pace. The sample starts at 50%. Adjust it and compare what you hear with the number shown. Only your explicit confirmation marks a match. Close the check to discard it. The sample never reads or writes device levels. FLOW does not record speech or change VoiceOver preferences. See [Apple’s VoiceOver welcome dialog instructions](https://support.apple.com/en-gb/guide/voiceover/vo2682/10/mac/27).

FLOW now yields Control–Option–Space while VoiceOver is detected. Use **Quick Tools** in the menu bar. The saved preference stays intact. When VoiceOver stops, FLOW rechecks the active app, pause state and shortcut availability. The menu reports the result.

**Pending on the Mac.** The first-use welcome screen opened, but macOS continued reporting VoiceOver off. The user deferred this check. No speech, real shortcut handoff, focus order or spoken slider values are credited. The simulated tests exercise the state transitions and conflicts. The walkthrough covers a sample slider. The real menu, setup, search and preview controls still need a VoiceOver navigation pass.

## Full screen

<img src="FullScreen.png" width="900" alt="Actual full-screen dashboard content showing the controls beside the edge map with a simulated 54 percent brightness">

The capture shows the app's own view during a real Space transition. The desktop check uses the production Dashboard and window button in a separate SwiftUI test app with a temporary workspace, a simulated foreground app and sample brightness. It skips the normal launch routine. It captures no other windows or screen content.

Run `./Scripts/check-desktop.sh --full-screen` separately when a visible Space transition is appropriate. It posts clicks only to the test process. The regular automated suite keeps its offscreen test.

| Check | Observation |
| --- | --- |
| Original window | 1112 × 758 points at (179, 126) |
| Enter using FLOW’s header button | One native entry notification, full-screen style and Exit Full Screen label |
| Full-screen frame | 1470 × 923 points at (0, 0) on a 1470 × 956 screen |
| Change Controls to Gestures | Same window and button state |
| Exit using FLOW’s header button | One native exit notification, original position and size restored, Enter Full Screen label |

## Automated evidence

The app source revision is `b3d957d`. The release notes and screenshots are separate from the tested code.

| Automated check | Result |
| --- | --- |
| `swift test` | 365 passed, repeated in a separate checkout |
| `swift test -c release` | 343 passed |
| `./Scripts/test-source-release.sh` | Repeated archives identical, 365 tests passed from unpacked source, clean Homebrew install and removal passed |
| `./Scripts/test-source-tap.sh 29cd8c1` | Isolated Homebrew install of 0.8.0, upgrade to 0.8.1, verification and removal preserved test settings |
| `./Scripts/test-homebrew.sh .build/FLOW.app` and `./Scripts/test-prepare-release.sh` | 9 cask checks and 12 staging checks passed |
| Installed development copy | Strict signature check and eight file hashes matched. Startup reached ready with no contact helper. Settings, previous settings and seven practice reports remained byte-identical. |

The input suite ran through `./Scripts/verify-local.sh` with the saved rules during the 0.8.1 work. The final settings-only changes left the recognizer and routing code unchanged.

- The saved assignment audit found 50 of 50 intended matches and zero of 170 unintended matches. All 120 interruptions blocked the first gesture and all 120 subsequent slides recovered.
- The saved profile replay used 656 public recordings across five profiles and 13 key conditions. All 42,640 replays produced zero proposals and zero preview frames. These recordings exercise ordinary motion. They cannot establish intentional edge accuracy.
- All 1,920 constructed app-route controls and 93,000 generated turns matched. These runs exercise software with simulated actions. No physical test ran.
- The optional prebuilt distribution route still requires a signing team, trusted signatures and notarization for the app and helper. The planned free source route remains private pending licensing, hardware qualification and publication review. See the [source release guide](../../Planning/Source-Release.md).
