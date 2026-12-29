# FLOW 0.12.0

24 December 2026 · Build 26 · Apple silicon · macOS 27.2.1 · [Source](https://github.com/vishalbg02/flow-gestures/commit/1acfa4076db1d1c5f5facb1c2ca4745060ccd883)

## Start with your trackpad

Choose an edge to see its movement. Select it again to see the other direction. The diagram shows where to start and lift. It doesn't listen to your trackpad. Open Controls when you're ready.

<img src="SetupClean.png" width="745" alt="FLOW welcome screen with a right edge diagram">

<img src="SetupCleanSmall.png" width="550" alt="Welcome in a small light window">

## Use FLOW

**Controls** shows the active profile and available devices. Select **Turn on gestures**, choose whether to include sound, then confirm. Switch to another app before trying a gesture. Use the menu bar to stop or pause. The confirmation checks the actual trackpad inventory and configured actions. It runs no gesture simulations.

<img src="ControlsClean.png" width="745" alt="Trackpad map beside Turn on gestures with brightness, sound, playback and tool controls below">

**Gestures** lets you choose an action, movement and sensitivity for each edge. The drawing shows the direction of travel. **Double taps** and **Trackpad area** open the relevant profile settings.

<img src="GesturesClean.png" width="745" alt="Four gesture assignments beside an illustration of the selected movement">

**Profiles** starts with Default. Add an app only when you want different behavior. Existing configurations are retained on normal upgrades. App-specific exclusions still take priority.

<img src="ProfilesClean.png" width="745" alt="One default profile showing the gestures used across apps">

**Quick Tools** opens installed applications from the active profile. Links and Apple Shortcuts require review. You can also set a keyboard shortcut and arrange windows in pairs.

<img src="QuickTools.png" width="745" alt="Launchable applications and a button to customize Quick Tools">

**Settings** groups appearance and login, feedback, Quick Tools and recovery. The release interface excludes diagnostics, practice reports, trial prompts and development update tools.

<img src="SettingsClean.png" width="745" alt="General settings and appearance options">

## Checks and limits

These images are native test renders using example device readings and app names. The installed app’s welcome window was also inspected on the Mac. No active contact helper or prior settings were present on first launch. The setup and navigation checks left hardware actions disabled.

The debug and optimized suites passed 447 and 425 cases respectively. The separate test runner exercised 24 configurations of the new defaults, with all 148 intended matches, zero matches in 484 ordinary examples, 384 interruptions blocked and 384 recoveries. These are automated examples. Physical accuracy, spoken VoiceOver feedback and wider hardware support still need qualification.

The package passed strict local signature verification and nine Homebrew cask checks. Seven optional prebuilt release checks remain blocked by missing Developer ID team, signatures and notarization evidence. The [source release](../../Planning/Source-Release.md) still requires rights review and a public distribution decision.
