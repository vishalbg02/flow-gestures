# FLOW · Feasibility and the first 14 working days

[Product plan](../../FLOW-PLAN.md) · [Native design](Native-Design.md)  
Evidence collected 16 December 2026 · No implementation or live gesture tests

**Updated requirement** — [Physical trackpad edges](Physical-Trackpad-Edges.md) are mandatory. That brief defines the proposed first experiment and takes priority over the broader schedule below.

## 1. What we know

The workspace was empty before these planning documents. Read-only checks reported macOS 27.2.1, Apple silicon, Xcode 27.3, Swift 6.4.4, macOS SDK 27.3 and an Apple Internal Keyboard / Trackpad. The installed SDK and running OS are different. The HID listing identifies devices. Gesture access requires a separate live test. No Magic Mouse, Magic Trackpad, external mouse or second display has been qualified.

Apple documents [trackpad touches and gesture delivery to app views](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/HandlingTouchEvents/HandlingTouchEvents.html). A [global AppKit monitor](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents%28matching%3Ahandler%3A%29) observes copies sent to other apps. It cannot cancel delivery and misses events sent to its own app. See also [local and global monitors](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html). The installed AppKit NSEvent.h confirms these distinctions. No reviewed source guarantees continuous global raw contacts on all Apple pointing devices. The [current gesture recognizer guidance](https://developer.apple.com/documentation/appkit/gestures) also covers direct touches on a display, a different input from indirect trackpad touches.

[Brink's author](https://dev.to/ali_ms_a400956ccbe447a39e/i-built-a-mac-app-in-rust-that-turns-the-edges-of-the-trackpad-into-controls-18bh) and [OpenGestures](https://github.com/01wil/OpenGestures) describe use of private MultitouchSupport for raw input. Their results cannot establish public API feasibility for FLOW. Evaluate a narrow private provider as an alternative in planning. Its implementation and release remain undecided.

## 2. Capability matrix

“Candidate” means a plausible documented route, pending measurement. “Investigate” means there is a material unknown. “Hold” means no release commitment. Track **local or global**, **observe or consume**, **source known or unknown**, and **permission granted or effective** independently for every row.

| Input | Route and status | What must be demonstrated |
|---|---|---|
| Global keyboard chord | Candidate. Register a specific chord through the system hotkey API. The installed HIToolbox CarbonEvents.h declares RegisterEventHotKey. | Registration, collision behavior, repeat, layout changes, pause/unregister, focus changes, relaunch. Use an explicit recorder local to FLOW. No stream of typed keys. |
| Screen edge or corner | Candidate. Derive from pointer location, display topology, event modifiers and monotonic dwell timers. | Background and own-window coverage without duplicate delivery. Handle negative origins, scale factors, mirrored displays, shared edges, Dock, menu bar and Hot Corners. |
| Ordinary mouse button, double-click, hold, scroll | Candidate for observation via AppKit or [Quartz event taps](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29). | Button identity, drag safety, scroll phase when present, wheel ticks, momentum and pass-through. A button that also navigates Back is unsuitable for a silent replacement. |
| Mouse strokes, sequences, modifier combinations | Investigate after single inputs. Compose verified inputs in the recognizer. | Bound duration, ambiguity, cancellation, missed release, sequence-prefix collision and interference with dragging. |
| Built-in and Magic Trackpad | Candidate inside a receiving view for supported AppKit events. Test both devices individually. | Pinch, rotate, swipe, hold, tap, multiple contacts, phase and cancellation in a focused view. Test background visibility separately. Ordinary pointer motion is insufficient evidence. |
| Physical edge slides, raw finger positions and counts across other apps | Mandatory physical slide. Public route unverified, private route under review. | Require real start coordinates, continuous movement, contact end and safe coexistence. A local test, synthetic replay or inferred scroll direction cannot pass this gate. |
| Magic Mouse | Candidate as pointer for tested events. Investigate touch-specific gestures separately. | Distinguish ordinary pointer/scroll from authentic touch contacts. Never infer touch count or surface zone from product name. |
| Device discovery and per-device rules | Candidate for inventory via [IOHIDManager](https://developer.apple.com/documentation/iokit/iohidmanager_h). Event association remains separate research. | Two devices connected, interleaved use, reconnect and sleep. Disable device-specific matches if source is ambiguous. No keyboard report collection. |
| Frontmost application | Candidate via [NSWorkspace activation](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification) and current context. | Verify a switch midway through a gesture cancels it. Snapshot the origin before a FLOW panel appears. Never use window titles or content as context. |
| Exclusive remapping | Hold for separate evaluation. A passive monitor cannot suppress. | Assess only after observation is stable. Require narrowly scoped operation, pass-through on failure and no lost clicks, stuck buttons or self-triggering actions. |

### Actions

| Action | Proposal and limiting case |
|---|---|
| Open or activate an app, open HTTPS, switch profile, show picker or HUD | First candidates. Use [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace/openapplication%28at%3Aconfiguration%3Acompletionhandler%3A%29) for local targets. Report request accepted separately from completion inside another app. Validate URLs, display the destination, reject custom schemes and embedded credentials in imports. |
| Run an Apple Shortcut | User selects a local Shortcut and confirms linkage. [Apple documents command-line execution](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac). Use a fixed executable and separate arguments without a shell. Handle rename, prompts, cancellation, service errors and timeout. A Shortcut can change later and may access a network. Stop waiting does not undo its effects. |
| Volume, mute and output selection | Probe Core Audio for each active endpoint, including [main volume](https://developer.apple.com/documentation/audiotoolbox/kaudiohardwareservicedeviceproperty_virtualmainvolume). Check writability independently, cap changes and stop on route change. Test built-in, Bluetooth, USB and display audio. |
| Move, resize or restore windows | Later, per app and window. Verify permission and [settable attributes](https://developer.apple.com/documentation/applicationservices/1459972-axuielementisattributesettable) at execution. Handle custom windows, full screen, Spaces, focus changes and partial success. |
| Send shortcut, app switching by synthetic input, Mission Control, media keys | Prefer direct activation or a user-selected Shortcut. Treat posting events as a separate restricted capability. Avoid assumed keyboard layouts, hidden key codes, recursion and default claims of global control. |
| Focus, notifications, lock and sleep | Validate each separately. Offer user-created Shortcuts only where available. Require confirmation for disruptive actions. No silent action on import. |
| Display brightness and keyboard backlight | Research only. Internal panel, external monitor and keyboard are distinct hardware paths. No private calls in the baseline. Software dimming must be labeled separately if ever offered. |
| Haptics | Optional local feedback on supported hardware. Always pair with a visible alternative and allow disabling it. |
| Scripts and native extensions | Outside first release. Arbitrary commands in imported JSON are forbidden. Start with reviewed, declarative actions only. |

## 3. Permissions, privacy and recovery

Check access separately for each feature. [Input Monitoring](https://support.apple.com/guide/mac-help/control-access-to-input-monitoring-on-mac-mchl4cedafb6/mac), event posting, cross-app window control and Apple Events automation are separate operations. Use [listen access preflight](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess%28%29) where relevant. Check actual provider creation and delivery as well. Never request Full Disk Access, Screen Recording or administrator rights for baseline functionality.

Apple [announced changes for macOS 27.3](https://developer.apple.com/news/?id=oqng0zjk), including a split of Device Control and Data Access into System & App Protection Override and Accessibility, with narrower target grants and ask-each-time options. Check [release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes) and test on the running version. Label instructions by OS and operation. Do not assume that a single grant enables control of every app, that listening grants posting, or that FLOW qualifies for assistive technology entitlements.

| Task | Minimum planned behavior | On failure |
|---|---|---|
| View settings, open picker via menu, local practice | No request for global monitoring. | Keep core usable even if all elevated access is denied. |
| Register user-approved chord | Attempt narrow registration and verify it. | Explain unavailable chord, choose another or use menu. Never silently broaden monitoring. |
| Observe pointer or scroll outside FLOW | Choose the smallest useful mask. Measure exact access by OS, provider and event family. | Stop affected provider, discard pending gesture and offer keyboard fallback. |
| Manipulate another app | Verify only when adding that action and again at dispatch. | Identify blocked target. No retry loop and no unrelated grants. |
| Invoke external automation | Explicit linkage and disclosure of external effects. Apple Events consent only if that route is actually used. | Report rejected, timed out or unknown result accurately. |

**Data minimization.** No content capture, clipboard, titles, passwords, keyboard stream, device serial numbers or raw input files. Keep only transient recognizer state and user-configured bindings. Show recent outcomes only if enabled, at most 20 abstract records in memory, cleared on quit or Clear. Diagnostics export requires a preview and opt-in. Strip app identifiers, paths, URLs, hardware IDs and Shortcut names by default. Never log raw events. Use synthetic fixtures for replay and aggregate counts for hardware trials.

**Pause and failure.** First invalidate the current execution generation, then cancel timers and queued work, dismiss panels, unregister action chords and stop monitors. Retain only a separately chosen resume chord if the user explicitly opted in. Pause persists across restart. A crash during startup should offer Start Paused and restore last-good config. On an event tap timeout invalidate the current gesture, attempt bounded recovery, then show degraded status. After wake, re-check permissions, devices, frontmost app and displays. Never replay stale input.

**Import.** Parse as data with version, size, depth and action-count limits. Reject unknown executable fields, unsupported versions, loops without bounds and invalid links. Show a diff of triggers, targets and requested access. Import disabled, require fresh linking of external actions, then explicit enable. Preserve the old configuration if any stage fails. No automatic trust from a file's origin.

## 4. Earlier broad protocol for reference

The physical-edge experiment takes priority. Day numbers below are provisional. Defer the shell, shortcut demo and other work until the core requirement passes.

Use one stable test app identity and a visible, manually started input lab. No persistent monitoring at login. Test in the foreground, with a different app active, then with FLOW's window closed. Separate results by OS build, actual device, connection, sandbox/signing mode, permission state and competing utilities. A missing device is **untested**.

| Working day | Work | Evidence |
|---|---|---|
| 1 | Confirm owner decisions and test hardware. Fix lab identity, select OS matrix, define event vocabulary. | Scope, data exclusions, environment and stop criteria. |
| 2 | Build the smallest local AppKit receiving surface and explicit start/stop. | Local events vs missing fields, built-in trackpad. |
| 3 | Compare local and global AppKit delivery across Finder, Safari and an editor. | Event family matrix and duplicate counts. |
| 4 | Test narrow listen-only Quartz observation, hotkey registration and denial states separately. | Provider creation, actual delivery, pass-through and consent matrix. |
| 5 | Review physical contact evidence and interference tests. | If unproven, keep the gate open and defer other features. |
| 6 | Trial side segments, dwell, exit/rearm, focus change, drags, Dock and shared borders. | Intended attempts and negative examples per display. |
| 7 | Test external devices where available, interleaved input and reconnect. | Per-device evidence, unknown-source behavior and untested rows. |
| 8 | Prove shortcut → Quick Tools → selected app. Then trial pointer → same picker. | End-to-end outcomes, focus restoration and failures. |
| 9 | Verify rehearsal, exclusions, pause, revocation, sleep/wake and emergency recovery. | Failure records, no stale dispatch, preliminary timings. |
| 10 | Review scope and design together. | Explicit proceed, narrow or stop decision by capability. |
| 11–12 | If the next phase is approved, build shell, settings store, menu pause and one editor from the design spec. | Reopen, restore and permission-free onboarding checks. |
| 13–14 | Connect one proven input, preview and action through the same matcher. | Automated replay, one hardware demo and documented gaps. |

### Proposed decision thresholds

- **P0 screening** — For each candidate and context, do 30 deliberate tries plus 100 comparable non-trigger actions such as ordinary scrolling, diagonal exits and selection drags. Target at least 29/30 intended matches, zero duplicate dispatches and zero unintended actions in that sample. Any destructive or interfering event blocks the affected feature. Count a missing event as a miss. This small sample cannot establish general reliability.
- **Go** — Only a proven physical edge slide with safe pointer behavior can satisfy the core input requirement. See the linked study for the separate release checks.
- **Reconsider** — If the private route is the only workable one, explicitly decide whether its distribution, compatibility and permission trade-offs are acceptable before finalizing.
- **Beta qualification** — Repeat per advertised device and OS combination with at least 100 intended trials, target ≥98 correct, zero duplicate dispatches, 500 negative trials, and at least two hours of ordinary mixed work. Record false activations per hour, misses and sample sizes. Test independent users, multi-display setups, cold launches, fresh grants, upgrades and 10 sleep/wake cycles. One untested combination cannot inherit a passing label.
- **Privacy and reliability** — Review configuration, diagnostics, crash paths, invalid migrations, imports, observer lifetime and pause races. Confirm offline startup, idle network silence attributable to FLOW and the absence of input content in logs. Qualify a signed release separately from a development build.

**Evidence record for each trial set** — build identifier, OS/build, device class and transport, app class, display arrangement, permissions, provider and mode, trigger parameters, attempts, correct, missed, duplicates, false activations, exposure time, original app side effects, timing percentiles, disposition and reproduction notes. Attach synthetic fixture IDs separately. Do not attach raw user input.

### Performance plan

Use a release build without debugger. Record hardware and OS. Warm up for two minutes, then measure three ten-minute idle windows with the main window closed and active providers identified. Compare paused, listening, visible UI and active gesture runs. Record steady and peak physical memory footprint, average CPU using 100% as one core, and app-attributed traffic. Keep the handover goals of <1% idle CPU, <80 MB steady idle footprint and zero idle outbound requests as hypotheses.

Measure p50, p95 and worst-case latencies using monotonic timestamps over at least 1,000 synthetic recognizer events plus separate real trials. Start recognition timing when the decisive event or dwell deadline arrives. Target p95 <5 ms to decision and <10 ms from decision to adapter start. Report intentional dwell, waiting for user interaction, target app completion and perceived end-to-end time separately. Target p95 <100 ms for local UI acknowledgement. Prove recovery after rapid events and slow adapters before optimizing.

### Offline decision timing

Run `./Scripts/check-latency.sh` on a Mac to compile an optimized copy of FlowCore and time synthetic events. Each of the five-profile and 100-profile workloads targets the last profile, covers every edge in both directions and discards 16 warm-up rounds. A second finger interrupts half the strokes. Assertions check the selected edge, direction, proposed action and absence of duplicate actions. Each interval covers one call to LiveRouter. Clock reads contribute overhead. Sub-microsecond samples are sensitive to clock resolution. The test reports p50, p95 and maximum in nanoseconds and flags a p95 at or above 5 ms for review.

The proposed targets for helper transport, adapter start, visible acknowledgement, resource use and real gestures still need separate measurements. A successful synthetic run cannot establish end-to-end latency or hardware compatibility.
