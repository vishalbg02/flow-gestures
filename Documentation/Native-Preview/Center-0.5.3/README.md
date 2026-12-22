# FLOW 0.5.3 · Center turn and the menu bar

22 December 2026 · Build 11 · Apple silicon · macOS 27.2.1 · Local test build

The [previous guided practice](../Check-0.5/Trial/README.md) needed eight attempts for the two bottom directions. The report recorded four modifier issues and two inward overshoots. It did not identify the precise cause of those key failures. This build offers an alternative that removes the key requirement from bottom turns. Existing settings stay in place.

## Try it safely

Open **Gesture check** and select **Try bottom edge without a key** when offered. Press **Start** to begin the two-direction exercise. Follow the in-app guide. Closing discards the trial. **Save counts & close** replaces the local draft practice summary with aggregate counts. Neither option applies the rule. To apply it later, select the bottom edge, choose **Center turn · No key**, then review before saving. Ordinary gestures and system controls stay disconnected from the rehearsal.

The new mode starts in the center third of the bottom 6% of the trackpad. Move inward by 5.5% to 20% of the height, then travel at least 18% of its width. A full reversal or a retreat of more than 7.5% after the slide starts cancels the action. The router commits once on lift. Double taps need a fresh press of the selected key, defaulting to Option. A keyless tap pair cannot start playback.

## The menu panel

[Dark](MenuDark.png) · [Light](MenuLight.png) · [Paused](MenuPaused.png) · [Pinned profile](MenuPinned.png)

Select an edge to inspect its rule. Open the detail row to edit it. The profile menu supports temporary pinning. Playback, Quick Tools, brightness and sound controls use their respective action paths. Opening the panel does not enable sound. The panel blocks background gesture dispatch while it is presented. The pictures are offscreen renders with simulated availability.

[Safari example](SafariExample.png) · [Safari profile review](SafariGuide.png) · [Local snapshots](ProfileSnapshots.png)

The Safari guide compares a tutorial with the current setup and stages changes through the normal review screen. Local snapshots keep up to five user-created copies with review before restore and confirmation before deletion. The pictured copies are test fixtures.

## Verification

| Check | Result |
| --- | --- |
| Debug and optimized XCTest | 253 debug and 235 release tests passed. The suites overlap. |
| Public recordings | 656 recordings × 5 saved profiles × 2 key conditions × 12 configurations gave 78,720 replays. These are reused recordings with synthetic key state. |
| Bottom center only | Zero proposed actions and zero bottom preview frames. Two left-edge palm recordings still produced 205 left preview frames. |
| Full draft including center turn | Zero proposed actions or preview frames in 6,560 replays. |
| Constructed paths for the full center draft | 1,680 matched on lift across four edges. 240 double-direction bottom paths were rejected. All 1,920 extra-contact and 1,920 context-change cases were blocked. |
| Native install | Bundle identifiers and file hashes checked, startup journal ready, no capture helper running. Settings, backup and both prior practice reports retained their hashes. |
| GitHub clean checkout | Revision `a2df6f5` built independently, passed 253 debug tests, verified local signatures and passed the Homebrew dry run. The additional route matrix was checked separately at `2c60529`. |
| Packaging | Isolated staging passed its checks. ZIP extraction preserved the app, the SHA-256 matched and Homebrew's CaskLoader parsed the generated cask. The release checks rejected the ad hoc build. |

Reproduce from the repository root with `./Scripts/verify-local.sh`, optionally passing a local settings file. Then run `./Scripts/test-prepare-release.sh` and `./Scripts/test-homebrew.sh`. See [Homebrew preparation](../../Planning/Homebrew.md) for publication order.

**Open checks** include real center-turn accuracy, pointing safety, interactive menu behavior, other machines, trusted Developer ID signatures, notarization and an actual Homebrew install and upgrade. No public release has been made. The [recording provenance](../Turn-0.4/Corpus/README.md) explains why automated replay alone cannot establish physical performance.
