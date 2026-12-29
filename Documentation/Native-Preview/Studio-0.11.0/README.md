# FLOW 0.11.0

24 December 2026 · Build 25 · Apple silicon · macOS 27.2.1 · [Source revision](https://github.com/vishalbg02/flow-gestures/commit/8c8f2c9a1f49c991eb5ffb6a89a3005be10c9ba5)

## Which profile will run?

**Overview** shows the active rule at the top, including a pin or exclusion, available gestures and the last action when present. The preview below can show a different profile without changing the active one. In this example Finder is in front, Safari is pinned and the preview still shows Default. Choose **Show Safari** to line them up.

<img src="OverviewPinned.png" width="820" alt="Overview with Safari pinned for Finder and a separate preview of the default profile">

Drag the sidebar divider to resize it. Use its menu for a preset or press **⌃⌘S** to hide or show navigation. Compact windows open the sidebar temporarily and keep your wider window preference. The example below shows a simulated gesture. Opening the comparison does not dispatch the example action.

<img src="TemporarySidebar.png" width="720" alt="Compact comparison of an inward turn and a straight slide, with the sidebar visible">

## Who will see a change?

In the editor, open **Check changes** and choose an edge. Compare the saved action and the draft, including inherited defaults, overrides and changes to activation. Use the menu at the end of a row to adjust that assignment. You can undo an adjustment before saving. In a large library, type an app name or identifier to narrow the list.

<img src="Editor3.png" width="435" alt="Dark editor with a new Quick Tools rule and the saved volume rule side by side"> <img src="DraftLibraryLight.png" width="435" alt="Light editor showing inherited changes and a filter across 100 example profiles">

## Quick Tools on this Mac

Open **Settings → Quick Tools → Change…** and choose **Start recording**. Press a letter, number or Space with two or more modifiers including Control or Command. Escape cancels recording. Review the keys before saving. **Use default** selects Control–Option–Space. **Clear** followed by **Save and turn off** removes the custom binding.

The field only records while focused. FLOW checks for known conflicts and reserves the new shortcut before releasing the previous one. Other apps may still use overlapping shortcuts. The physical key selection stays local to this Mac. FLOW releases the shortcut while VoiceOver runs. The menu bar remains available.

<img src="ShortcutDark.png" width="430" alt="Shortcut recording controls and a separate Save and enable button"> <img src="QuickToolsChoices.png" width="320" alt="Quick Tools picker with numbered choices and an unavailable app shown dimmed">

The picker opens near the pointer and stays on the visible screen. Choose a number or use the arrows to select a tool, then confirm with Return. A disabled entry cannot run. Opening the picker alone does not launch a tool.

### Use a screen edge

In **Settings → Quick Tools**, choose a display and an outside edge. The blue marks show the usable area. Choose **Custom** to set the range from the top of the display, then set the wait before opening and the cooldown before another attempt. Move back inside the display before trying again. Shared borders, corners, the Dock and drags are excluded. This optional trigger lasts for the session. It is separate from physical trackpad gestures.

<img src="ScreenEdgeLight.png" width="500" alt="Display diagram with custom edge range, wait, cooldown and restore defaults">

For level adjustments, open **Settings → Feedback**, choose **Top** or **Bottom**, then use **Preview display** to see the position.

## Verification

These images come from the native layout tests using example data. The app was built from the revision above. The [stricter session checks](https://github.com/vishalbg02/flow-gestures/commit/08625e6) ran afterward against the same app sources.

| Check | Observed result |
| --- | --- |
| XCTest | 444 debug and 422 optimized cases passed. The unpacked source also passed 444 debug cases. |
| Saved rules, simulated availability | All 50 intended actions matched. None of 170 ordinary examples matched. All 120 interruptions were blocked and all 120 follow-up slides matched. |
| Public recordings | 656 recordings with 132,280 frames × 5 saved profiles × 13 key conditions. Zero proposals and zero preview frames across 42,640 replays. |
| Constructed movements | 93,000 generated turn variants recognized in the intended direction on lift. Separate route checks recognized 1,920 transformed controls and blocked 1,920 extra contacts and 1,920 focus changes. |
| Offscreen checks | The window button and Flow Pad passed. A second checkout of the pushed revision passed 444 debug cases. |
| Packaging | The source archive reproduced byte for byte. Isolated Homebrew passed a fresh install, upgrade from 0.10.0 and uninstall with test settings intact. Nine cask and twelve staging checks passed. |
| Local installation | The installed app and helper passed strict signature verification. Startup completed with the helper inactive. Settings, the previous settings file and seven practice reports matched their original checksums. |

The session runner now checks factory defaults separately from any supplied settings. Each passed 72 simulated sessions with 764 of 764 intended matches, zero unintended matches in 2,492 ordinary examples, 1,992 interruptions blocked and all 1,992 follow-ups recognized. The [negative tests](../../../Scripts/test-session-results.sh) caught 332 unintended matches in the old straight-slide fixture. They also rejected a configuration with no actions, malformed data and a missing file. These results describe the examples in this simulation.

To reproduce the automated checks with a local settings file and the [replay corpus](../../../Scripts/replay-corpus.sh), run from the repository root on a development Mac.

```sh
./Scripts/verify-local.sh "$HOME/Library/Application Support/local.flow.studio/settings.json"
./Scripts/test-source-release.sh
./Scripts/test-source-tap.sh 5b85415
```

Public recordings cover ordinary input. The constructed turns and screen layouts do not measure physical accuracy or real display behavior. The shortcut tests use simulated registration and local key events. Live global delivery, spoken VoiceOver feedback, extended trackpad use, physical multi-display checks and wider OS coverage remain open.

No public release was created. The [source inventory](../../Planning/Source-Inventory.md) describes outstanding license and artwork review. Seven prebuilt distribution checks remain blocked by the missing Developer ID team, trusted signatures and notarization evidence. The local Homebrew source tests use an isolated installation.
