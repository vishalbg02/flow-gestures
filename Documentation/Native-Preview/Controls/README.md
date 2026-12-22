# FLOW 0.2.0 · Native controls

Local Apple silicon build 2, verified on macOS 27.2.1 on 20–21 December 2026. The user Applications copy is independent of the build directory. Rebuilding with `./Scripts/build.sh` updates only `.build/FLOW.app`.

## What works

- Controls opens first. The built-in display slider and sun buttons use the current panel and clamp values to 5–100%. An unavailable panel disables the controls. Playback targets the system media session. A sent command does not guarantee that the target supports it.
- Quick Tools uses the previous foreground app when FLOW is in front. The Controls icons open individual tools. The picker waits for a choice. Use Quick Tools to pin a profile or Settings to enable the optional shortcut. Excluded source apps still win over a pin.
- Review rules shows the preview profile. Enabling background gestures explicitly starts the helper for this session. Other foreground apps select their own rules automatically unless pinned. Dismissing the window leaves the menu bar running. Pause, practice, saving settings, session changes and sleep stop live input. The native comparison and practice screens remain simulations.
- By default, brightness uses the left edge, track navigation uses the bottom and double-tapping the bottom toggles playback. The top opens Quick Tools. A profile can override these. A live slide needs at least 12% travel along the pad, with any required modifier held through lift. A fresh press must precede touch by at most 500 ms. Level changes commit once on lift. The optional inward turn uses no key. Volume, mute, zoom and cursor filtering are disconnected.
- The approved ribbon is packaged as FlowRibbon.icns. The running app uses the approved icon PNG and the menu bar uses the full-color mark. The identifier remains local.flow.studio.

## Checks

- [50 automated checks](Tests.log) passed, covering rendering, matching, trigger cancellation, per-app overrides, pins, exclusions, brightness limits and one-shot media dispatch. Automated gesture paths are synthetic. [Dark](Controls.png) and [compact](ControlsCompact.png) renders use a fixture level.
- The [device check](light.log) measured a small reduction and restoration on the built-in display. The packaged brightness buttons separately went from 39.86% to 33.61% and back. Direct slider value assignment was unavailable to UI automation.
- No active player was reported at the time of the media check. A silent local MediaPlayer receiver confirmed that it was the current target before the [two system toggles](media.log). It received pause and resume, then ended the test session. No personal track was skipped. Previous and next were checked by command routing only.
- The Quick Tools picker showed context-specific entries, a Notes shortcut opened Notes, Escape returned to Controls, and the editor opened directly on Quick Tools. Safari's right-edge override appeared in rule review. The user's existing settings and backup matched their prelaunch hashes. The [running icon](RunningIcon.png) matched the Finder icon and About showed the blue ribbon. The menu bar color and Dock rendering were not visually inspected.
- [Build log](Build.log) and [manifest](Build.sha256) cover the local, ad hoc signed package. The installed copy matched the project build and passed strict signature verification. This is not a notarized release.

## Remaining evidence

Background gestures ship off. Earlier guided trials recorded erroneous confirmations during pointing. Physical cross-app operation, false positives, longer runs and recovery with the new live router remain unverified. The private DisplayServices, MediaRemote and MultitouchSupport integrations are version-dependent. No external display support is claimed.
