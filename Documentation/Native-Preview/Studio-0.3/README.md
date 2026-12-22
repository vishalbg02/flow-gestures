# FLOW 0.3.0 · local build 3

21 December 2026 · Apple silicon · macOS 27.2.1 (26B131) · local.flow.studio

**Installed for evaluation.** Background actions, the screen-edge picker, pointer stabilization and sound start off. The built-in trackpad source uses a private macOS framework. This build is signed locally for development. Hardware qualification and distribution are open.

[Controls](Controls.png) · [Practice](Practice.png) · [Zone editor](Editor2.png) · [Profiles](Profiles.png) · [Setup](SetupWide.png) · [Running icon](RunningIcon.png)

## What to try

Open Controls → Review rules → Test safely. Choose **Start movement check**. Read the cue, do one movement, then lift. FLOW disconnects input while you read each result. Continue with Return. The seven checks cover two intended slides and five ordinary movements. Results describe the observed contacts and remain in memory until another session or quit. A reported palm or pointing task describes the instruction. FLOW cannot independently verify the user's intention or see contacts the hardware suppressed.

**Run simulation** uses generated paths, the selected profile and a simulated writable sound output. The real installed Default profile used Slide only on the right. The corrected simulation matched both intended slides. One of five ordinary actions also matched, pointing without a key. A held Option key, a scroll, simulated contact growth and a drag were blocked. This is a reproducible example of a collision. It does not estimate the rate of real-world false activations. The profile was preserved. Prefer Fresh Option or Inward turn for a trial before enabling gestures.

## Implementation and limits

| Area | Included | Remaining evidence or constraints |
| --- | --- | --- |
| Physical input | Four edges, adjustable side starts and sensitivity, corner map, exclusive top-right double tap, bottom swipe or double tap, reversed axes, direct, fresh/held key, timed hold and inward turn | Direct slide and paused pointing can look identical. The size check detects some widening contacts. No universal palm classifier. |
| Level controls | Relative changes on lift, 16 or 64 steps, optional Shift + Option chord for Option/Shift level rules, HUD styles and three haptic patterns | The chord is chosen before contact. Key changes cancel. macOS decides how haptic patterns feel. External display control and live Zoom remain outside this build. |
| Audio | Session opt-in volume and mute with device verification and explicit unmute. See [sound checks](../Sound.md). | The real output probe was read-only. All write paths in this run used test doubles. Fixed or unreadable routes stay disabled. |
| Pointer | Optional built-in-device movement suppression after a recognized level preview, with an expiring lease and Accessibility preflight | Filter stayed off. Initial movement can move the cursor. Requires independent mouse, drag and drift checks. |
| App rules | Exclusions, automatic and pinned profiles, four presets, edit review, narrower scope, local undo, import and export | Inspect missing apps and Shortcut names locally. Keyboard registration is disabled on import. |
| Quick Tools | App or HTTPS targets and reviewed named Apple Shortcuts, explicit selection, arrow keys, visible drag pad and Escape. Optional Control + Option screen-edge dwell opens the picker. | No shortcut was executed. Screen-edge monitor needs real multi-display, Dock and custom-menu trials. |
| Setup | First-use walkthrough, menu controls, theme choice, reduced motion, menu-only mode, login service and manual Login Items fallback | macOS reported the login service unavailable for this copy. No login, permission or menu-only changes were made. |
| Updates | Local bundle signature, publisher and version comparison, optional repeat check of the selected file on launch | No public feed, notarized package or automatic installer. This Mac had zero valid signing identities. Ad hoc builds cannot establish a trusted publisher. |

## Evidence

| Check | Result |
| --- | --- |
| [Debug XCTest log](Debug.log) | 102 passed, 64 core and 38 integration/layout. |
| [Release XCTest log](Release.log) | 93 passed, 64 core and 29 integration/layout. The nine additional debug tests depend on debug fixtures. Both runs cover overlapping cases. |
| [Synthetic matrix](../../../Tests/FlowCoreTests/StrokeMatrixTests.swift) | 480 slides across four edges, five modifiers, two axis settings, six durations and two directions. Each proposed one correctly directed change at lift. No action was proposed in 636 interrupted strokes. |
| [Release package](Build.log) | Strict deep signature verification succeeded. [Installed file hashes](Build.sha256) matched the build for the executable, helper, plist and five resources. |
| Real Mac | Launch, no spurious Dock warning, sound and gestures off, draft preset preview and cancellation, arrow selection and Escape dismissal, saved profile simulation. Both stored configuration hashes unchanged. No real media, volume or pointer commands in this run. |
| Helper | The packaged helper reported READY and 145 streamed frames in a brief connection check. Frames were counted without saving contact data. Idle after the check. This establishes connectivity only. |
| [Icon measurements](Icons.log) | macOS rendered FLOW, Brave, Calculator, Notes and App Store at 100 visible center pixels on a 122-pixel canvas using [this check](MeasureIcons.swift). This samples the system-rendered icon. The running app no longer sets an oversized custom Dock image. |

Reproduce from the repository root with `swift test`, `swift test -c release`, `./Scripts/build.sh` and `codesign --verify --deep --strict .build/FLOW.app`. Set `FLOW_RENDER_DIR` to an existing directory for offscreen render exports. The supplied screenshots are test renders with fixture data. Never infer hardware safety from them.

## Research used in this build

Reviewed source only at the linked revisions. No external gesture utility was installed or executed.

- [SlideSense](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/SlideEngine.swift) distinguishes taps and slides and cancels on extra fingers. FLOW keeps lift as the commit point, rejects stale samples and treats approach frames separately from release.
- [TrackpadEdge](https://github.com/IslamovMukhammad/TrackpadEdge/blob/d9110c300335592a29461e7a3c03257f6a8f2639/Sources/TrackpadEdge/Gesture/EdgeGesture.swift) tracks contact identity and rejects ambiguous sequences. FLOW tests finger changes and an additional contact at every stage.
- [EdgeControl](https://github.com/leecdiang/EdgeControl/blob/fbac05829d7ad295fbd7a1ce3830abdb35b5219a/EdgeControl/Feedback/DetentTracker.swift) separates feedback steps from raw position. FLOW emits a tick when the displayed level changes and clears the last value on release.
- [slidr-free](https://github.com/YuriGao/slidr-free/blob/66965376f5743d9a6fe8cc28b55985af06baef13/Sources/SlidrFreeApp/GestureTestController.swift) reports distinct failure causes. FLOW shows the winning profile or a cancellation reason in practice.
- [OpenGestures](https://github.com/01wil/OpenGestures/blob/a53017dc289366031b6fc68ca8909b6fb500a177/Sources/Config/SystemGestureConflicts.swift) surfaces conflicts. FLOW shows overrides, exclusion priority and modifier caveats before enabling.
- [hot-corners-macos](https://github.com/vovsi/hot-corners-macos/blob/2372ab146f3b220901bad0edf4ed7bed649318f1/Sources/Xangle/CornerMonitor.swift) checks screen geometry and suppresses immediate retriggering. FLOW uses a separate optional outer-edge dwell with explicit selection.

## Remaining release work

Follow [physical tests](../../Planning/Physical-Trackpad-Edges.md#proposed-p0-decision-tests), [beta qualification](../../Planning/Feasibility.md) and the [launch checklist](../../Planning/Launch-Features.md). Outstanding work includes real cross-app accuracy and negative trials, sleep and lock, fresh permission and upgrade tests, supported OS and device coverage, independent users, long ordinary use, physical audio and haptics, a trusted update channel and Developer ID signing and notarization. Window pairs, workflow execution, recipe sharing and other later roadmap items remain separate from this release.
