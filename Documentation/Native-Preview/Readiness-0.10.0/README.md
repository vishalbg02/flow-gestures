# FLOW 0.10.0 · Session checks and interface

Development build 24 · Apple silicon · macOS 27.2.1 · App revision `1eb2ac3`

## The interface

These are native SwiftUI views rendered in offscreen AppKit windows. The levels, active apps and device states shown here are fixtures. No gesture starts from a screenshot or preview.

<img width="820" src="ControlsFull.png" alt="Dark wide Controls window with a blue ribbon beside the brightness control and an interactive trackpad map">

The ribbon follows the level in Controls. The thin strands in the sidebar are static. A blue marker follows the selected page, while a separate dot and text show whether gestures are running. Reduced motion keeps the selection change immediate. The trackpad map on wide screens also appears in the menu bar. Choose an edge there to read its movement and assignment. Only the labelled controls change system levels.

<img width="570" src="ControlsCompact.png" alt="Light 790 by 565 Controls window including the Background gestures review button">

<img width="300" src="MenuDark.png" alt="Dark FLOW menu with the selected right edge and control shortcuts"> <img width="300" src="MenuLight.png" alt="Light FLOW menu with the same gesture map">

**Learn FLOW** starts with two choices. The trackpad guide shows the movement, and the Quick Tools guide lets you preview a selection. Neither guide starts background gestures.

<img width="740" src="SetupWide.png" alt="Setup with a blue wave and options for trackpad edges and Quick Tools">

<img width="740" src="GesturesLight.png" alt="Light gesture editor showing the path of a right-edge inward turn">

**Profiles** opens on Apps. Try “Safari calculator” or “right sound”. The search matches an app, a visible tool name or a gesture with its associated action. Expand a result for its saved assignments. A pin can override these rules while you work in other apps. Exclusions still take priority. Choose Presets to start from an example, or Snapshots for saved local copies.

<img width="740" src="Profiles.png" alt="Searchable app profiles with app icons, gesture filters and Pin and Edit controls">

**Settings** groups appearance, login and VoiceOver under General. Use Feedback for precision, stabilization and haptics. Quick Tools includes screen edges and keyboard access. Updates and Recovery have their own sections. Press **⌘K** and type “pointer stabilization”, “Homebrew”, or “factory reset” to jump to the corresponding section. A factory reset still requires a review.

<img width="740" src="SettingsWide.png" alt="Settings tabs and visual previews of automatic, light and dark appearance">

## Before enabling gestures

Choose **Controls → Review rules** or **Start gestures** in the menu. FLOW runs a local simulation and checks for one built-in trackpad. The simulation covers available assignments across automatic profiles, or the pinned profile, with exclusions respected. It checks both directions, double taps, ordinary movements, interruptions and follow-up slides. A different audio route, pin, display, player availability or configuration invalidates the corresponding review. The menu also checks the current app again.

If the intended actions or interruption trials fail, enabling stays unavailable. An accidental match displays a warning with a link to the full gesture check. **Enable anyway** lets an experienced user keep a deliberate activation choice. A clear simulation cannot predict every movement. The diagrams below show different test configurations.

<img width="550" src="SessionCaution.png" alt="An older slide configuration produces a warning about ordinary movement">

<img width="550" src="SessionClear.png" alt="The recommended turns produce no unintended matches in this simulated session">

Fresh installations now use inward turns for both sides. The top and bottom use a fresh Option press plus a turn. The corner and bottom double taps still require Option. Existing settings are loaded unchanged, including older straight-slide rules. To compare alternatives without overwriting a profile, open **Overview → Check all gestures**.

## Verification

The session check uses twelve combinations of audio, display and player availability with automatic selection and each of five pins. The same paths are reused across combinations. These counts measure software behavior and do not estimate the probability of accidental gestures in daily use.

| Session configuration | Intended matches | Unintended matches | Interruptions blocked | Follow-up matches |
| --- | ---: | ---: | ---: | ---: |
| Original fresh Option slides | 764/764 | 332/2,492 | 1,992/1,992 | 1,992/1,992 |
| New factory turns | 764/764 | 0/2,492 | 1,992/1,992 | 1,992/1,992 |
| Saved five-profile configuration | 764/764 | 0/2,492 | 1,992/1,992 | 1,992/1,992 |

The original baseline used the straight-slide fixture at `7fe76c9`. The saved settings and new factory turns were checked separately. Use `./Scripts/check-desktop.sh --offscreen-sessions` to check the factory configuration, or append a local settings file for a read-only comparison. The command prints aggregate counts only.

| Check | Evidence |
| --- | --- |
| Public input recordings | 656 recordings, 132,280 frames, 42,640 replays across saved profiles and key conditions. Zero action proposals and zero preview frames |
| Constructed controls | 1,920 correct lifts, 1,920 second contacts blocked, 1,920 app changes blocked |
| Generated turn paths | 93,000/93,000 correct directions on lift |
| Saved settings, automatic selection | 50/50 intended, 0/170 unintended. All 120 interruptions blocked and all 120 subsequent slides matched |
| Maximum library | 100 profiles, 1,000 intended matches, 2,400 interruptions blocked and 2,400 follow-up matches. Cancellation discarded the partial rehearsal |
| Native interface | Offscreen window controls, Flow Pad input, light and dark menus, compact and wide screens, settings sections with reduced motion and large text requested |
| Simulated device changes | Updated mute feedback, delayed audio readback, fresh press after a cancelled drag, shared display edges and staggered layouts |
| Swift tests | 418 debug and 396 optimized cases passed. A separate checkout pulled from origin and an extracted source snapshot each passed all 418 debug cases |
| Local Homebrew | The isolated tap installed 0.9.0, upgraded to 0.10.0 and uninstalled it with fixture settings intact. A separate fresh source installation also passed |
| Local app installation | The installed app reached ready with all eight bundle checksums matching. Settings, backup and seven practice reports were byte-identical. The contact helper remained off |
| Optional prebuilt distribution | Nine cask checks and twelve staging checks passed. Seven publisher identity, signing and notarization checks still block binary distribution |

To repeat the local checks on macOS, run these commands from the repository. The second command checks the factory configuration separately from the saved settings.

```sh
./Scripts/verify-local.sh "$HOME/Library/Application Support/local.flow.studio/settings.json"
.build/Desktop-offscreen-sessions/FLOW-Desktop
./Scripts/test-source-release.sh
./Scripts/test-source-tap.sh 7c13cf4
```

## Remaining qualification

The full-screen button was tested offscreen here. The last real Space transition is documented in [0.8.1](../Access-0.8.1/README.md). The physical trackpad, haptic response, multiple real displays, VoiceOver speech and keyboard handoff still need interactive checks. The extended everyday trial remains deferred. The [launch checklist](../../Planning/Launch-Features.md) also tracks cross-version support, current competitor comparisons and independent beginner usability testing.

The [free source route](../../Planning/Source-Release.md) remains private. It requires license and artwork decisions, publication approval and a clean install from a public download. The optional binary signing checks are separate. No public release or public Homebrew tap was created.
