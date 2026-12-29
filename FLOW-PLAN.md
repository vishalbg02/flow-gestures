# FLOW
*Make your Mac flow.*

**Product review · Updated 24 December 2026 · P0 in progress**

[FLOW 0.12.0 · First launch and controls](Documentation/Native-Preview/Personal-0.12.0/README.md) · [FLOW 0.11.0 · Profiles and Quick Tools](Documentation/Native-Preview/Studio-0.11.0/README.md) · [FLOW 0.10.0 · Session checks and interface](Documentation/Native-Preview/Readiness-0.10.0/README.md) · [FLOW 0.9.0 · Quick Tools and recovery](Documentation/Native-Preview/Recovery-0.9.0/README.md) · [FLOW 0.8.1 · Keyboard and accessibility](Documentation/Native-Preview/Access-0.8.1/README.md) · [FLOW 0.8.0 · Menu controls and full screen](Documentation/Native-Preview/Controls-0.8.0/README.md) · [FLOW 0.7.0 · Precision and reliability](Documentation/Native-Preview/Precision-0.7.0/README.md) · [FLOW 0.6.1 · Setup and app exclusions](Documentation/Native-Preview/Setup-0.6.1/README.md) · [Everyday testing](Documentation/Native-Preview/Everyday-0.5.9/README.md)

[Launch feature checklist](Documentation/Planning/Launch-Features.md) · [Native app design](Documentation/Planning/Native-Design.md) · [Feasibility and first 14 days](Documentation/Planning/Feasibility.md)

## The decision

**Physical trackpad-edge gestures are mandatory.** The [physical-edge research brief](Documentation/Planning/Physical-Trackpad-Edges.md) supersedes the earlier public-only release assumption and P0 criteria. First prove a background one-finger edge slide with safe ordinary pointer behavior. Provider selection, distribution and schedule remain open. The [launch target](Documentation/Planning/Launch-Features.md) now combines physical media and level controls with app-specific automation, gesture rehearsal and conflict checks. The first beta covers a smaller set.

Keep the name and tagline for planning, Swift, SwiftUI + AppKit, open source, local processing, menu bar, stable navigation, optional providers, visual automation ambition and user control over permissions. The proposed changes below concern the order of delivery, the evidence behind features and what a beginner sees.

### Secondary demo after the physical-edge requirement passes

> I want the same motion to bring up the tools for whatever I am doing.

1. Choose **Quick Tools**. Try it in a small mock display in FLOW. Hold Option and rest the pointer midway along the right edge. A narrow picker opens with Notes, Calculator and a third app you choose. Nothing launches during practice.
2. Pick a real display and exclude corners. Test with a browser in front. FLOW explains “Right edge detected · Safari · Browsing → Quick Tools. No action ran.” Approve the rule.
3. Repeat over Xcode and see Terminal, Simulator and Documentation instead. Only installed apps and user-selected links appear. **One trigger, two contexts.** A registered shortcut opens the same picker if edge input is unavailable.
4. Pause from the menu bar. The trigger is released. On resume, an excluded app or disconnected display stays excluded or unavailable.

This is a proposed demo. The picker takes an explicit click or Return. Merely brushing the edge never launches anything. First verify the shortcut → picker → app route. Then add the edge route. Test whether a small, contextual set of choices actually beats opening Spotlight.

## Why someone would keep FLOW installed

The first audience is a Mac user who switches between a few work contexts and wants to keep their hands on the same device. Start with developers and students who regularly move between a browser, editor, PDF viewer and calls. A useful measure is how often they still use a custom rule after a week, with no accidental actions. Ask volunteer testers directly. No background analytics.

| Existing option | What it already does well | How FLOW should earn a place |
|---|---|---|
| [SlideSense](https://github.com/shashvat1965/slidesense) | Physical trackpad sliders for volume and brightness, optional modifier, media controls and haptics. | Prove safe activation and show which app-specific rule would run before enabling it. See the [source comparison and P0 recommendation](Documentation/Planning/SlideSense-Comparison.md). |
| [Brink](https://zerowing.in/brink/) | Direct physical-edge controls. Its [author describes a private input dependency](https://dev.to/ali_ms_a400956ccbe447a39e/i-built-a-mac-app-in-rust-that-turns-the-edges-of-the-trackpad-into-controls-18bh). | Let the same action work via a visible pad, screen edge or shortcut. Show the actual scope. |
| [BetterTouchTool](https://docs.folivora.ai/docs/configuration/global-vs-app-specific/) | App-specific mappings and [continuous slides on all four edges](https://docs.folivora.ai/docs/trackpad-mouse/continuous-gestures/). | Show how an edit affects other apps and test both intended and accidental gestures before saving. |
| [Trill](https://trill.everydaymactools.com/) | Gesture sets, recording a gesture by performing it, edge controls and window management. | Let users check a proposed rule against an existing profile and see exactly what would change. |
| [LinearMouse](https://github.com/linearmouse/linearmouse/blob/main/Documentation/Configuration.md) | Device and app configuration for pointers. | Let the user check whether a mapping still works on another Mac or with only a trackpad. |
| [OpenGestures](https://github.com/01wil/OpenGestures) and [TrackpadEdge](https://github.com/IslamovMukhammad/TrackpadEdge) | Open-source gesture utilities already exist. | Publish a reproducible hardware matrix and portable, reviewable presets. |
| [Hot Corners](https://support.apple.com/en-mk/guide/mac-help/-mchlp3000/mac) and [Shortcuts](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac) | Built-in corners, modifier keys and automation. | Add adjustable edge segments, context and a safe way to rehearse an existing Shortcut. |

**Open source and per-app profiles alone are weak differentiators.** The strongest product idea is testable personalization. Users can see what their Mac detected, why a rule won, what else might happen and how to change it.

## Feature decisions

**Full launch target.** Include the [SlideSense feature set and FLOW launch checklist](Documentation/Planning/Launch-Features.md). The table below gives the development order. The new launch checklist governs the expanded stable release scope.

| Priority | Feature and concrete behavior | Ship when |
|---|---|---|
| Launch | **Physical edge controls** for brightness, volume, mute, previous/next and play/pause. Swappable sides, adjustable starting zones, modifier choices, fine control, haptics, optional pointer stabilization and a live level display. | Each action passes its device, permission, cancellation and accidental-input checks. A screen-edge slider cannot substitute for physical input. |
| Launch | **Check my changes**. Rehearse a rule edit across apps, compare before and after, flag collisions and test ordinary pointing. | The same matcher powers rehearsal and execution. A conflicting edit never silently overrides a working binding. |
| First | **Test Gesture + Why?** Show input, scope, matching conditions, winning rule, skipped rules and intended action. Test uses the live matcher with execution disconnected. | A failed test can distinguish missing permission, unknown device, unmet threshold, excluded app and conflict. |
| First | **Quick Tools** with 2–5 choices, a shortcut, a screen-edge trigger if qualified, manual profile pinning and foreground-app overrides. | The original app context survives the picker taking focus. Cancel leaves no action behind. |
| First | **Safer defaults** including pause, per-app exclusions, one-step undo for edits, a last-known-good config and previews of permission changes. | Denial or revocation leaves unrelated rules useful. |
| First, conditional | **Edge segments**. Allow the middle of an outer display edge, a dwell time and a modifier. Exclude shared display borders, corners and drags by default. | Real users can move between screens, use the Dock and scroll without accidental dispatch. |
| Prototype early | **Flow Pad**. Summon a small visible native surface by shortcut. Start a fresh movement inside it to pick a direction or adjust a slider. Try indirect touches only in the receiving view. | If raw touches are unreliable, retain click, arrow keys and local scroll. Compare completion time with the picker. No invisible full-screen overlay. |
| Next | **Portable profiles**. Show what works, missing apps, device dependencies and proposed fallbacks before import. Offer a shortcut alternative for each unavailable gesture. | No imported rule runs without review and local binding. |
| Next | **Volume strip**. Open an explicit slider at a screen edge, then adjust inside the panel. Support only writable outputs and use a FLOW HUD. | No leaked scroll into the document, no runaway momentum, safe output-device change. |
| Next | **Window pairs**. One action arranges two selected apps and offers Restore. | Both windows are controllable, prior geometry is saved in memory, partial failure and changed displays have clear recovery. |
| Later | **Rehearse a workflow**. Step through an ordered list with simulated contexts, estimated delays and required permissions before enabling. | The same validated model powers the list, JSON and eventual canvas. |
| Later | **Share a recipe** as a readable file with requirements, examples and tests. | Schema migration, import review, provenance and limits are in place. |

### Example starter recipes

- **Study** — While Preview is frontmost, open a picker for Notes, Calculator and a chosen reference site. Bind a keyboard fallback for a laptop on the move.
- **Development** — Show Terminal and the installed editor from the same motion. Allow a deliberately linked “Start project” Shortcut after review. Never execute a command from a shared profile.
- **Presentation** — Pin the profile, silence optional feedback, disable edge rules and keep manual commands. Restore the previous selection when unpinned.
- **Gaming** — Exclude selected games. Release affected shortcut registrations and cancel pending gestures. Do not silently apply automatic game detection.
- **Media** — Offer an explicit volume control only when the output permits it. A fixed-volume display gets an Open Sound Settings alternative.

### Scope for the first public beta

**Include** proven physical trackpad-edge input, one locally built native app, a menu bar control, local settings, safe onboarding, registered shortcuts, one qualified pointer interaction, Test Gesture, Quick Tools, app and HTTPS launch, profile overrides, exclusions, permission recovery and configuration restore. Add mouse buttons and one selected Apple Shortcut only after their individual checks. No synthetic keys in the default setup.

**Between beta and stable launch** qualify the physical controls, feedback, optional updates, portable profiles and change checks in the [launch checklist](Documentation/Planning/Launch-Features.md). Keep the beta narrow enough to isolate input failures.

**Beyond launch** consider global finger-count rules, hardware-specific attribution, system-wide remapping, branching workflows, scripts, extension execution, gallery, appearance studio and sync. A build using private calls is excluded from the Mac App Store and TestFlight. No mandatory account, analytics, backend, language model or network service.

## Architecture to start with

Use Swift Observation for presentation state, OSLog for redacted service diagnostics and XCTest for deterministic logic and integration suites. Keep the runtime in Swift unless a measured bottleneck justifies a separate language.

One Xcode app target for signing, resources, settings and distribution. One local Swift package with a few targets. Split targets into standalone packages only when reuse or testing justifies it. Keep the proposed logical modules.

| Boundary | Owns | Must stay out |
|---|---|---|
| FlowCore | Typed input facts, capability scope, deterministic recognizers, rule ranking, profiles, action plans, replay clock | OS handles, UI, disk access |
| MacIntegration | AppKit and Quartz providers, hotkey registration, device discovery, display geometry, app context, permission probes, action adapters | Profile priority and view state |
| FlowRuntime | Provider lifetime, immutable config snapshots, bounded scheduling, cancellation, versioned local storage, redacted diagnostics | SwiftUI controls and unbounded logging |
| DesignSystem | Native presentation primitives, tokens, accessible components and preview fixtures | Hardware objects, permission requests, action execution |
| FLOW app | Composes the targets, owns navigation, onboarding, menu bar and transient panels | Recognition logic or input polling |

**Runtime path** — Provider → normalized event → recognizer → rule resolution against a context snapshot → execution policy → action adapter → result. A rehearsal ends at the policy boundary with a preview. Recheck pause, generation and permissions at dispatch. The platform callback never waits for disk, UI, logging or an automation. Coalesce pointer moves carefully, preserve crossings and terminal events, reset on dropped sequences. Keep OS objects on their owning thread. Use Swift concurrency for bounded downstream work and main-actor UI updates.

**Rule model** — A stable ID, enabled state, trigger, input scope, optional app/display/device filters, timing, profile, action and feedback. Distinguish detected devices from attributable events. A rule that requires an unknown device cannot silently become global. Keep input bindings and reusable actions separate so a shortcut and an edge can invoke the same picker.

**Priority** — Pause, exclusions and safety blocks win first. A pinned profile replaces automatic selection. Otherwise use the frontmost app’s profile, then Default. Within the effective profile prefer an explicit app match, then verified device, then display, then general rules. A profile can explicitly suppress inheritance. Fall back to Default only for an absent binding with inheritance enabled. A denied action never falls through to a different action. Block equal-priority overlaps when saving and refuse ambiguous imported rules. One winner per discrete activation. A hold or continuous control has an explicit begin, update and end lifecycle.

**Storage** — Versioned JSON in Application Support with atomic replacement, last-good copy, migration tests and undo. Persist configured shortcuts, never typed content. Separate local grants and device associations from portable files. No SQLite until a concrete query/history requirement appears. No root, kernel extensions, script runtime, injected code or privileged helper. A limited private touch provider remains under evaluation.

**Expansion** — First compose an ordered action list with conditions, cancellation, time limits and bounded repeats. Later project it onto nodes with a keyboard-accessible list alternative. Start extensions as declarative recipes referencing allowlisted actions. A manifest alone cannot contain arbitrary native code safely. Consider separately isolated execution and a security review before any third-party executable extension.

## Schedule and evidence

These are the original solo full-time estimates for the core. The expanded launch checklist requires a new estimate after P0, including separate hardware qualification, feedback and update testing. No stable launch date has been set.

| Elapsed working weeks | Proposed outcome | Exit question |
|---|---|---|
| 1–2 | Proposed P0 physical-edge proof after authorization | Does a physical slide work across foreground apps without interfering with ordinary input? |
| 3–4 | App shell, configuration, permission UX, menu bar and recovery | Can someone create, pause, edit and restore a rule? |
| 5–6 | Shared matcher, test mode, Quick Tools, app and URL actions | Does the rehearsal predict the real dispatch? |
| 7–8 | App profiles, exclusions, displays, optional qualified providers | Does the same motion behave correctly across contexts? |
| 9–12 | Hardware and OS testing, usability, accessibility, signing and beta | Can volunteers install, understand and safely disable it? |
| 13–16 | Core fixes, documentation, migration and beta review | Are the supported combinations and remaining limitations published? |
| Re-estimate after P0 | Complete the stable launch checklist and repeat the competitive review | Can users demonstrate all advertised controls, preview changes and recover safely on supported hardware? |
| Subsequent releases | Budget another 4–8 weeks for action packs and ordered workflows, then re-estimate the canvas and executable extensions independently | Which features have real demand and a safe implementation? |

**Validation before widening scope.** Recruit five Mac users, including someone unfamiliar with automation tools. Give them a shortcut, an edge exercise, a conflict and a permission denial. Aim for four of five to create a rule and explain what it will do within two minutes without coaching. Ask everyone to pause it. After a week, ask what they retained and what fired unexpectedly. These are proposed pilot criteria, with no results yet.

## Identity and release review

- **FLOW** remains the working name. [Logitech Flow](https://www.logitech.com/en-us/software/flow) operates in the mouse/keyboard space and [Flow](https://docs.flow.app/settings/) is already a Mac menu bar timer. This is a concrete discoverability risk. Use “FLOW — Mac Gestures & Automation” as a descriptive working listing. Do a similarity search for software in intended markets before paying for identity work. [IP India](https://tmrsearch.ipindia.gov.in/tmrpublicsearch/) presents authentication and CAPTCHA. [USPTO clearance guidance](https://www.uspto.gov/trademarks/search/comprehensive-clearance-search-similar-trademarks) explains why exact matches alone are insufficient. Legal clearance is open.
- **Repository** — [vishalbg02/flow-macos](https://github.com/vishalbg02/flow-macos) is private. A public distribution location is still needed for Homebrew.
- **Domains** — the [.app registry lookup](https://pubapi.registry.google/rdap/domain/flowmac.app) returned “not found” for flowmac.app. The .io WHOIS lookup reported “Domain not found” for flowmac.io and DNS returned NXDOMAIN. Neither is a purchase guarantee. Confirm registrar terms and control before committing to io.flowmac.Flow. Decide a stable signing identity before permission testing.
- **License** — keep [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) proposed pending confirmation. The [dependency review](Documentation/Planning/Source-Inventory.md#dependency-and-license-review) found no blocker in the shipped files and lists what the owner must confirm. Publish license, notices as applicable, contribution and conduct guidelines, security reporting, supported hardware table, decisions, reproducible build steps, uninstall guide, changelog and dependency inventory.
- **Distribution** — publish reviewed source on [GitHub Free](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and prepare a third-party Homebrew formula that builds locally. No App Store submission, subscriptions or required paid publishing services. Keep prebuilt apps outside the source launch and retain signature checks for any future binary route. Installation remains manual. Public release checks are optional and off by default. See the [source inventory](Documentation/Planning/Source-Inventory.md) and [source guide](Documentation/Planning/Source-Release.md).

## Decisions to finalize

1. **Product promise confirmed** — physical trackpad-edge gestures are required. A shortcut, screen edge or visible pad is supplementary. The open question is whether a private provider can meet the reliability and distribution requirements.
2. **First support target** — start on Apple silicon, propose macOS 15 as a candidate floor and test 15, 26 and 27 before publishing compatibility. Keep Intel open pending actual test hardware.
3. **Release** — retain FLOW provisionally, Apache 2.0 proposed, free source distribution first. Settle the public brand and identifier before release investment.

**Current state · 24 December 2026** — [FLOW 0.12.0](Documentation/Native-Preview/Personal-0.12.0/README.md) starts with one default profile and a single home in Controls. The packaged app uses live device availability and current settings for activation. Lab trials and simulated gestures are confined to development and automated checks. Extended use, spoken VoiceOver testing and public distribution remain open.

[FLOW 0.11.0](Documentation/Native-Preview/Studio-0.11.0/README.md) shows the active profile and a separate preview, compares saved and draft rules across apps and adds custom Quick Tools shortcuts and display-edge ranges. The saved settings matched 764 intended actions and ignored 2,492 ordinary examples across 72 simulated sessions. Extended use and VoiceOver remain open.

[FLOW 0.10.0](Documentation/Native-Preview/Readiness-0.10.0/README.md) uses inward turns on fresh installs and keeps saved activation choices. Controls and the menu rehearse available profiles before activation. The same simulated availability matrix yielded 332 accidental matches with the old straight-slide defaults and zero with the recommended turns across 2,492 ordinary examples. Real-world acceptance is still pending.

[FLOW 0.9.0](Documentation/Native-Preview/Recovery-0.9.0/README.md) adds Flow Pad navigation, missing-app repair, optional expected actions for shared recipes, window recovery and review before undo. All 93,000 generated turns passed. An isolated Homebrew test upgraded 0.8.1 to 0.9.0. VoiceOver speech, hardware qualification and extended everyday use remain open.

[FLOW 0.7.0](Documentation/Native-Preview/Precision-0.7.0/README.md) separates fine adjustments from taps and adds source update verification. Automated checks include real helper process handoffs with a simulated clock, 32,000 isolated timing samples and a local Homebrew upgrade from 0.6.1. The everyday test is deferred.

[FLOW 0.6.1](Documentation/Native-Preview/Setup-0.6.1/README.md) includes the turn setup and exclusion review. Default left and right now use inward turns. Top and bottom require a fresh Option press and a turn. The migration preserves app overrides and the previous settings for Undo. The latest baseline had 20 unintended matches across 170 simulated ordinary movements. The new rules had none, retained 50 of 50 intended matches and recovered all 120 follow-up slides after interruptions.

Two partial everyday checks on 0.5.6 observed 380 and 489 touches with zero proposed actions. The second stopped at the helper restart boundary. The passive test in 0.5.9 uses one bounded helper for the entire half hour. A later check was manually stopped after 123 seconds. The [everyday report](Documentation/Native-Preview/Everyday-0.5.9/README.md) records the partial evidence and limits. [Earlier physical results](Documentation/Native-Preview/Reliability-0.5.5/README.md) and the [P0 lab](TrackpadLab/Evidence/RESULTS.md) remain historical baselines.

The [Homebrew formula](Documentation/Planning/Homebrew.md) builds from source. A local test tap exercised installation, upgrade and removal with test settings. The repository remains private. Launch still requires license and asset review, public download verification, and hardware and user qualification.
