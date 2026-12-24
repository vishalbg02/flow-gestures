# FLOW launch feature checklist

Updated 24 December 2026 · [Product plan](../../FLOW-PLAN.md) · [P0 results](../../TrackpadLab/Evidence/RESULTS.md) · [SlideSense source review](SlideSense-Comparison.md)

[FLOW 0.12.0](../Native-Preview/Personal-0.12.0/README.md) removes lab and simulation surfaces from the packaged app. The earlier practice and diagnostic checklist items below describe research goals. The user-facing design uses movement illustrations, real device availability and a direct path to enabling gestures.

[FLOW 0.11.0](../Native-Preview/Studio-0.11.0/README.md) adds saved and draft comparisons by app, single-assignment editing, custom keyboard shortcuts, display-edge ranges and level display placement. The session simulation passed for the five saved profiles. Global shortcut delivery, physical multi-display behavior and extended everyday use remain open. Checkboxes below include release qualification as well as implementation.

[FLOW 0.10.0](../Native-Preview/Readiness-0.10.0/README.md) adds pre-session rehearsal, factory turns, profile search, updated level feedback, display-edge checks and a common visual treatment across the window and menu. Simulations passed for the saved rules and new defaults across 72 sessions each. The physical and VoiceOver checks remain deferred.

[FLOW 0.9.0](../Native-Preview/Recovery-0.9.0/README.md) adds missing-app repair, reviewed recovery, numbered Flow Pad selection, checks for expected actions in shared recipes, and protection against restoring stale window positions. The saved profile replay produced zero proposals in 42,640 runs. Public recording replay cannot establish deliberate physical accuracy.

[FLOW 0.8.1](../Native-Preview/Access-0.8.1/README.md) verifies real full-screen entry and exit in an isolated dashboard, adds a local VoiceOver check, and protects the Quick Tools shortcut during simulated VoiceOver transitions. Spoken feedback and actual shortcut handoff are still pending.

[FLOW 0.8.0](../Native-Preview/Controls-0.8.0/README.md) adds an interactive menu for the four slide and two double-tap assignments, first-use guidance, full-screen controls and a 93,000-path turn regression suite. Physical validation remains open.

[FLOW 0.7.0](../Native-Preview/Precision-0.7.0/README.md) covers precision slide and tap separation, activation guidance, inherited swap undo, manual and opt-in update checks, subprocess handoffs and isolated Homebrew upgrades. Hardware validation and public releases remain open. See the [support inventory](Source-Inventory.md).

[FLOW 0.6.1](../Native-Preview/Setup-0.6.1/README.md) adds rule-specific setup previews, protection against accidental loss of app exclusions and checks for access loss during level slides. [FLOW 0.5.9](../Native-Preview/Everyday-0.5.9/README.md) adds the passive everyday test, separate full and stopped reports and a local Homebrew trial. The release target is a [free source build](Source-Release.md) with an optional Homebrew formula. [FLOW 0.5.5](../Native-Preview/Reliability-0.5.5/README.md) adds repeated-slide checks, per-app activation review, protection against stale device readings and simulated helper rotation tests. [FLOW 0.5.4](../Native-Preview/Progress-0.5.4/README.md) records two first-try bottom slides and adds physical zone guidance, rule explanations and menu session review. [FLOW 0.5.3](../Native-Preview/Center-0.5.3/README.md) covers keyless bottom turns, menu controls and automated checks. [FLOW 0.5.2](../Native-Preview/Check-0.5/Trial/README.md) records the previous physical practice. The [launch coverage table](../Native-Preview/Check-0.5/README.md#launch-coverage) describes remaining hardware and release gates. Local Quick Tools workflows now allow manual execution with separate approval for each step. See [0.4.2](../Native-Preview/Turn-0.4/Coach/README.md) for the previous physical results. See [0.4.0](../Native-Preview/Turn-0.4/README.md) for the original test matrix. The boxes below track production acceptance.

**Launch goal.** A user can adjust volume and brightness immediately after setup, personalize those same physical edges by app, and try a change without affecting their Mac. Every control below is a target for the first stable release. Empty boxes mean production acceptance is outstanding. The P0 lab and initial beta have narrower scopes.

## Physical controls and feedback

The baseline covers the [SlideSense feature list](https://github.com/shashvat1965/slidesense#features), [settings](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/Settings.swift#L79-L120) and [tap behavior](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/SlideEngine.swift#L233-L265). Build FLOW's own controls and visual design.

- [ ] **Right-edge volume and left-edge brightness.** Swap sides, assign each independently or switch either off. Start from the actual level. Clamp at the limits, preserve mute during volume slides and stop on device changes. Show why a fixed audio output or unsupported display is unavailable.
- [ ] **Media strip.** Swipe the bottom edge for previous or next, reverse the direction if preferred and optionally double-tap for play/pause. One action per gesture. Verify that scrolling, dragging and a single tap do nothing.
- [ ] **Quick mute.** Double-tap the top-right corner to toggle mute. Allow disabling or reassigning the corner. A tap sequence and a slide can never both execute. Show the resulting mute state.
- [ ] **Adjustable physical zones.** Change edge width and sensitivity, flip the vertical axis, choose full height, lower quarter or a custom segment, and exclude corners. Draw the active area and warn about overlapping assignments. Test both upward and downward travel from short segments.
- [ ] **Activation choice.** Offer verified modifier modes including Option, Control and Fn where supported. Qualify Shift, Command, hold and direct slide separately. Show OS shortcut conflicts. Cancel on key release, a second finger, drag, focus loss or stale input. Default to rehearsal until the chosen mode passes setup.
- [ ] **Fine adjustment.** Provide standard 16-step and precise 64-step ranges, an always-precise setting and temporary Shift + Option precision. Resolve that chord explicitly with the activation setting. Preserve the current value when changing precision.
- [ ] **Optional pointer stabilization.** Keep the pointer steady during an intentional slide. Release immediately on cancellation. Verify drift, text selection, dragging and a separate mouse before enabling the option.
- [ ] **Haptics and level display.** Choose strength or turn ticks off. Tick once per changed step on supported hardware. Provide an optional on-screen level display with System, Light and Dark appearances, readable values, reduced motion and a visual alternative on devices without haptics.
- [ ] **Menu bar and maintenance.** Include pause, active profile, permission status, guided setup, optional open at login and quiet operation without a Dock window. Offer manual updates first, plus opt-in automatic checks and verified updates for launch. Test failure recovery, preserve settings, and keep automatic network checks off by default.

## What should make FLOW worth switching to?

- [ ] **Test Gesture + Why?** Use the real matching rules with all actions disconnected. Show the physical input, frontmost app, winning rule, alternatives skipped and the reason. Explain a miss in plain language.
- [ ] **Check my changes.** Before saving, compare the existing and proposed results for the same gesture across selected apps. Flag unintended overrides, blocked bindings and missing permissions. Offer a narrower scope, a different gesture or cancel. Keep one-step undo and a last working configuration.
- [ ] **Practice ordinary movements too.** Guide the user through intended gestures, scrolling, palm contact, dragging and pointing with the activation key already down. Show actual matches, misses and accidental triggers separately. Keep summaries local. Allow retesting without changing real settings.
- [ ] **Quick Tools by app.** Offer a small picker, manual profile pinning, exclusions and a keyboard fallback. Let the user choose apps, HTTPS links or a reviewed Apple Shortcut. Preserve the original app context while the picker is open. Require an explicit selection before launching anything.
- [ ] **Portable, reviewable profiles.** Include Study, Development, Presentation and Media examples. Preview missing apps, hardware, permissions and conflicting rules on import. Require review before activation. Keep local permission grants and device identifiers out of shared files.

### Launch demonstration

Start with right-edge volume. Add a Safari-only rule for Quick Tools. Before saving, show this comparison in FLOW with no system action running.

| Context | Before | After | Explanation |
| --- | --- | --- | --- |
| Safari | Volume | Notes and Calculator picker | New Safari rule wins |
| Xcode | Terminal and Simulator picker | Same picker | Existing Xcode rule is unchanged |
| Finder | Volume | Volume | Default still applies |
| Excluded game | Disabled | Disabled | Exclusion takes priority |

Rehearse an accidental pointer move, fix any collision, enable the rule, try both apps and undo the edit. If someone cannot tell which app will change or accidentally changes a system level during rehearsal, the demo fails.

## Competitive checks before launch

| Reference | Existing capability to compare | What FLOW must demonstrate |
| --- | --- | --- |
| [SlideSense](https://github.com/shashvat1965/slidesense) | Physical controls, precision, feedback and media gestures | Match the everyday controls and keep them predictable after an app override. |
| [Brink](https://zerowing.in/brink/) | Four edges, adjustable start areas and assignable corners | Make zone ownership visible and prevent duplicate actions near corners. Evaluate top-edge keyboard lighting separately on supported hardware. |
| [BetterTouchTool](https://docs.folivora.ai/docs/trackpad-mouse/continuous-gestures/) | Continuous edge gestures, [app-specific triggers](https://docs.folivora.ai/docs/configuration/global-vs-app-specific/) and [floating menus](https://docs.folivora.ai/docs/floating-menus/showing-hiding/) | Compare setup time, correct predictions and recovery from a conflict using the same tasks. |
| [Trill](https://trill.everydaymactools.com/) | Gesture sets, learning a gesture by performing it, window management and media controls | Test whether before-and-after previews help people customize a set without breaking existing rules. |

Repeat the comparison on current versions before publishing launch claims. Record versions, hardware, observed behavior and unknowns. A feature missing from documentation remains unverified. Avoid claims of exclusivity unless supported by evidence.

**Release evidence.** Apply the [physical input gates](Physical-Trackpad-Edges.md#proposed-p0-decision-tests) and [beta qualification plan](Feasibility.md). Ask five new users to configure the Safari override, predict all four outcomes, resolve a conflict and undo the change. Aim for at least four completing the setup and predictions within two minutes without coaching. Require zero live side effects during rehearsal. Report sample sizes, misses and unintended activations with the supported hardware list.
