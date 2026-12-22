# FLOW 0.8.0 · Learn FLOW and menu controls

Build 21 · Apple silicon · macOS 27.2.1 · Development build

## First minute

Choose **Learn FLOW** in the sidebar or **Learn** at the bottom of the menu-bar panel. Pick **Trackpad edges** and click **Show up** or **Show down** to watch the movement. The preview uses the matching rules with all actions disconnected. The answer follows the saved direction settings. Choose **Next** to see how to enable the controls, or **Back** to explore Quick Tools. Leave gestures off to keep experimenting.

<img src="SetupCompact.png" width="620" alt="Learn FLOW offers Trackpad edges and Quick Tools as two starting points">

For Quick Tools, pick a sample item. Open Controls to leave setup, then use the menu-bar ribbon to open the real picker. The shortcut is optional. If registration fails during setup, FLOW leaves the new shortcut off. If saving fails, it releases the reservation. Setup tests use simulated reservations and a temporary directory.

## At the top of the screen

Click the ribbon icon. Select **Slides** to inspect the four edges or **Double taps** to inspect the top-right corner and bottom strip. Selecting a location only shows its assignment and instructions. Choose **Edit** to change the rule. The profile menu switches between automatic selection and a pin.

<img src="MenuDark.png" width="315" alt="Slides with per-edge instructions, device controls, Quick Tools, Learn and Pause">
<img src="MenuBottom.png" width="315" alt="Double taps with the bottom assignment selected">

The controls below the diagram can change your Mac. Enable volume and mute only when you want them. Enabling the control reads the current level. To start live gestures, choose **Start gestures**, review the assignments, then choose **Enable gestures**. Use **Stop gestures** or **Pause** to end the session. Practice and setup keep live controls off.

## Full screen

Click the diagonal arrows beside Search in the main window. The button targets that window alone. At 1,240 points and wider, Controls shows the interactive trackpad beside brightness, sound, playback and Quick Tools. Gestures uses a larger pad with a centered inspector. The header profile selects the preview. Live gestures follow the active app or an explicit pin.

<img src="ControlsFull.png" width="850" alt="Wide Controls dashboard with the trackpad guide beside playback and device controls">

The screenshots use fixture data. The offscreen button test sends process-local clicks into a test window that intercepts the native request before a Space changes. Outside clicks and unsupported windows produced no request. The button worked again when support returned. Actual Spaces transitions and VoiceOver navigation still need a hands-on check. The offscreen accessibility probe returned no button children.

## Recognition and reliability

Two generated curves reached the minimum inward depth just before turning vertically. The previous build rejected them on a borderline sample. A side turn can now wait for the next sample to confirm the new direction. A retreat toward the edge disqualifies this recovery. The original depth, travel and corridor requirements remain. Top and bottom matching are unchanged.

| Automated check | Result |
| --- | --- |
| Previous generated suite | Both misses recovered, 63,000 of 63,000 |
| Additional deterministic batch | 30,000 of 30,000, including one missed by 0.7.0 |
| Negative and recovery tests at the bend | 72 interruptions blocked and all 72 follow-ups matched, with zero duplicates |
| Public traces with saved rules | 656 inputs × 5 profiles × 13 key states, zero proposals and zero previews in 42,640 replays |
| Generated saved-rule examples | 50 of 50 intended, zero of 170 unintended, 120 of 120 blocked interruptions and 120 of 120 successful retries |
| Transformed paths | 1,920 correct releases, 1,920 second contacts blocked and 1,920 app changes blocked |
| XCTest | 349 debug and 327 optimized passed. Suites overlap. |
| Source packaging | Repeat archives matched, seven altered snapshots rejected and 349 tests passed from unpacked source |
| Local Homebrew | Install, 0.7.0 to 0.8.0 upgrade, launcher, signature and removal passed. Fixture settings survived. |
| Installed app | All eight bundle files matched. Settings, the previous settings and seven practice files retained their checksums. No contact helper started. |

App code and package tests used `ece10ae`. The button fixture was added in `feeb14c` and run separately. Run `./Scripts/verify-local.sh` to repeat the integration checks, `./Scripts/test-source-release.sh` for a source rehearsal and `./Scripts/test-source-tap.sh ae2d12d` for the upgrade. The [recording inventory](../Turn-0.4/Corpus/README.md) explains why public replays cannot measure intended physical turns on this Mac.

The everyday trial remains user-started and incomplete. No accuracy claim applies to real use. Independent setup, physical feedback, sleep and wake, other Macs and additional operating systems still need qualification. The repository remains private. Licensing, artwork review and public download checks remain open. The optional binary route still has seven Developer ID and notarization checks blocked. The planned [free source route](../../Planning/Source-Release.md) builds locally.
