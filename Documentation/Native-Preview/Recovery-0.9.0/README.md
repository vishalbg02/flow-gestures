# FLOW 0.9.0 · Quick Tools and recovery

Build 23 · Apple silicon · macOS 27.2.1 · Development build

## Try the changes

**Quick Tools → Open live picker** shows a numbered pad. Drag across it, scroll inside it, use the arrow keys or press a row number. Return opens the highlighted app or takes you to a separate review for an HTTPS link or Apple Shortcut. You can also click a row directly. Escape cancels. A missing app keeps its slot number, so another app cannot take its place by accident.

<img width="360" src="QuickToolsChoices.png" alt="The numbered Flow Pad with five choices and a disabled third slot">

**Profiles → Import** opens a draft. Use **Choose another app** on a new missing profile to move its rules to an installed app without an existing profile. **Replace** changes only the missing Quick Tools slot. You can undo the most recent replacement while reviewing the draft. The app checks the original profile again after you close the file chooser.

<img width="530" src="ProfileRepairLight.png" alt="A missing app and a separate missing tool with controls to replace each one in a draft">

**Settings → Review previous settings** shows what would change before applying the backup. Check any previously excluded apps and new Apple Shortcuts. A failed primary save retains the previous undo copy when rollback succeeds. A failed rollback reports the retained filename. Interrupted startup has its own paused recovery path.

**Quick Tools → Window Pairs** detects windows moved or resized since pairing. Restore skips these windows until you explicitly approve the exact positions under review. Changed positions, unavailable windows and a changed display layout can invalidate that approval. Forget leaves windows in place.

**Quick Tools → Rehearse a workflow** can include expected action names in a shared file. With this option enabled, version 2 records the actions shown in the current preview, including the effect of pinning or exclusions. Without it, export uses the original version 1 format. Both formats share app IDs, triggers and delays. Neither includes tool destinations. Import compares expected action names with local rules. A match says nothing about hardware availability or whether the same tools are installed. Editing an app or trigger clears its expectation. Imported steps remain preview-only.

<img width="435" src="Workflow.png" alt="Workflow rehearsal showing the optional expected actions checkbox and an excluded app">

| Local key | Where it works |
| --- | --- |
| ⌘F or ⌘K | Find a FLOW command on the dashboard |
| ⌘, | Open Settings from the dashboard |
| ⌘N | Add an app profile from Gestures or Profiles |
| ⌘S | Move to Check changes in the editor. On that page, save only after the review conditions are met. |

The dashboard rechecks its state before handling commands. The new commands are local to FLOW. No new global keyboard registration is required.

## Verification

The app and source archive used revision `9c4e2b1`. The later developer checks do not change the packaged executable. Images are native renders with fixture data. All action tests used fixtures or simulated input.

| Check | Observed result |
| --- | --- |
| Debug and optimized XCTest | 395 debug and 373 optimized tests passed |
| Public trace replay against five saved profiles | 656 files, 132,280 frames, 42,640 replays across 13 modifier conditions, zero proposals or preview frames |
| Saved rules | 50 of 50 intended matches, zero of 170 unintended matches, 120 of 120 interrupted strokes blocked and 120 of 120 follow-up strokes recovered |
| Constructed paths | 1,920 decisions in the expected direction on lift. All 1,920 extra-contact and 1,920 app-change cases blocked |
| Generated paths | 93,000 of 93,000 jittered bends and 1,920 of 1,920 rounded bends |
| Helper rotation | Simulated eight hours, 48 helper cycles, 2,928 expected decisions and 47 incomplete handoffs discarded |
| Finger identity | A release carrying a different finger ID cancels the pending stroke or tap pair. Empty contact lists can still end a stroke |
| Flow Pad | All 60 availability combinations for two to five items. Offscreen AppKit checks covered focus loss, drag bounds, modifiers and recovery |
| Window Pairs | 16 simulated tests including moved windows, stale approval, timeout and display changes |
| Save and recovery | Injected primary write failures, failed first save, invalid backups, review before undo and migration rollback checks |
| Source distribution | Repeat archives identical, 395 tests passed after extraction. An isolated Homebrew installation upgraded from 0.8.1, verified 0.9.0 and uninstalled with test settings intact |
| Optional binary distribution | 9 cask and 12 staging checks passed. Preflight still blocks on 7 team, signature and notarization checks |
| Installed development copy | Startup reached ready. All eight bundle hashes matched, settings and backup were unchanged, and all seven practice reports matched. No contact helper was running |

Run `./Scripts/verify-local.sh` from the repository on macOS. An optional argument points to a settings file for read-only analysis. The offscreen pad and migration checks were also run separately as they were added to this script. Run `./Scripts/test-source-release.sh` and `./Scripts/test-source-tap.sh 61eda24` for the source build and upgrade tests.

## Before a public release

VoiceOver speech, real shortcut handoff, intended gestures and the extended everyday check were deferred. No user-operated trial is credited here. The new app chooser, physical pad gestures, menu shortcut delivery and actual window restoration across displays still need interactive checks. The full-screen Space transition was verified on [0.8.1](../Access-0.8.1/README.md). This run used the offscreen window test.

Cross-version hardware checks, the independent beginner study, current competitive checks, license and artwork review, and a public source installation still remain. See the [launch checklist](../../Planning/Launch-Features.md) and [source inventory](../../Planning/Source-Inventory.md). No public release or tap was created.
