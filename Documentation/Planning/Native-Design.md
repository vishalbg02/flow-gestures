# FLOW · Native interaction specification

[Product plan](../../FLOW-PLAN.md) · [Technical checks](Feasibility.md)  
Draft for design approval · All sizes in points · Reference strings in English

## 1. Start with one useful rule

The first window answers “What can I do on this Mac?” The editor answers “What will happen if I do this here?” The menu bar answers “Is FLOW active, and how can I stop it?”

**Six onboarding steps in three short screens**

1. **Welcome + discover** — “Make your Mac flow.” Offer Try Quick Tools and Set Up Manually. Discover available device classes asynchronously without requesting protected access. Let the user continue if discovery is inconclusive.
2. **Capabilities + permissions** — show a suggested shortcut, a display edge and an in-window practice area. Label each with its actual scope. Select only one. Explain any required permission just before requesting it, with Continue Without Access. Offer the menu bar as a fallback.
3. **Test + activate** — practice in a simulated display or test on the desktop. Require a deliberate Enable Rule. On success show the menu bar location and Pause. Finish without enabling anything if skipped. Resume incomplete setup from Overview.

A simulated display teaches the interaction. Only a live desktop trial can establish background behavior. A disabled rule can still be edited.

## 2. Window and navigation

One restorable main window. Opening the app again brings it forward. Closing it leaves the menu bar running after onboarding, with a first-close explanation. Quit stops providers and queued work. Use [NavigationSplitView](https://developer.apple.com/documentation/swiftui/navigationsplitview), native toolbar and [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra). Use AppKit integration for event-receiving views and nonactivating feedback panels where appropriate. Follow the [sidebar guidance](https://developer.apple.com/design/human-interface-guidelines/sidebars).

| Dimension | Proposed behavior |
|---|---|
| Initial frame | 1140 × 740, centered and clamped to visible screen. Restore last valid position after display changes. Target minimum 760 × 520, permit smaller emergency fit with one scrollable pane when the screen requires it. |
| Sidebar | 208 default, adjustable 176–248. One native sidebar toggle. Remember user choice when returning to wide mode. |
| Library | 328 ideal, 284 minimum. Search, scope filters, compact two-line rows, Add Rule. |
| Inspector | 440 minimum in three-column mode. Content max 680 with flexible outer margins. Horizontal insets 20, vertical groups 20. |
| Wide ≥ 1000 | Sidebar, library, inspector if actual minima and dividers fit. On Gestures the device families live in a scope menu and inline filters. No fourth rail. |
| Medium 840–999 | Collapse sidebar first for Gestures. Keep library and inspector when they fit. Opening navigation temporarily replaces library space. Other sections use sidebar + detail. |
| Compact < 840 | One content column. Pick a row to push its editor. Back restores scroll, search and selection. Sidebar via toolbar. Collapse earlier if localized content needs space. |
| Height < 640 | Reduce nonessential gaps. Allow the editor body to scroll independently. Keep Save and Cancel reachable. Respect safe areas and system toolbar height. |

Sidebar order stays stable. **Overview · Gestures · Automations · Devices · Profiles · Extensions** above a separator, **General · Permissions · Diagnostics** below. Insert Automations and Extensions only with their first working feature. Context views such as Test Gesture open from a selected item. Avoid empty destinations for future promises.

Toolbar has sidebar toggle, title, profile picker, contextual search, Add and Test where applicable. Put overflow actions under More. Never hide Pause inside More in the menu bar. Use native back navigation and an explicit Save for multi-field edits. On navigation with a draft offer Save, Discard or Keep Editing. A saved enable switch applies immediately with Undo. Reload the matcher as a single transaction.

### Wide Gestures view · example after a successful rehearsal

```text
  FLOW             Gestures                  Browsing ▾       Search       +     Test
  ──────────────────────────────────────────────────────────────────────────────────
  Overview       │ All inputs ▾    Enabled ▾ │ Right edge                   Enabled
  Gestures       │                           │
  Devices        │ Right edge                │  ┌────────────────────┐   Display
  Profiles       │ ⌥ Hold · Quick Tools      │  │                    ┃   Built-in
                 │                           │  │                    ┃   Middle 60%
                 │ Keyboard                  │  └────────────────────┘
                 │ Quick Tools               │
                 │                           │  Trigger     Option + dwell  350 ms
  ─────────────  │                           │  In          Safari
  General        │                           │  Open        Quick Tools          ›
  Permissions    │                           │
  Diagnostics    │                           │  Last test   Matched · No action ran
                 │                           │              Why this rule?        ›
```

This is a layout sketch. The device preview must draw a display for pointer edges and a trackpad for physical touch. Never use the same diagram for both. A localized text description always accompanies the drawing.

## 3. Editor and rehearsal

**Editor order** — Name and enabled state → input preview and capability → trigger settings → profile/app/display scope → action and fallback → conflicts → Test → Save. Choose an action by verb, such as Open App, Open Link, Show Quick Tools or Switch Profile. Disclose required access beside the selected action. Hide thresholds unrelated to that input.

| Control | Initial design and validation |
|---|---|
| Edge selector | Choose display, side and start/end percentages. Initial right side, 20–80%, Option held before entry, 350 ms dwell. Use a 4 pt entry band and 16 pt inward retreat to rearm. Defaults are trial values. Reject overlapping intervals of equal priority. |
| Timing | Dwell 150–1500 ms, 50 ms steps. Cooldown 0–3000 ms, 50 ms steps, initial 500 ms. Numeric input alongside slider. Restore Defaults affects this trigger only. |
| Shortcut recorder | Explicit Start Recording inside the focused control. Display normalized chord, Escape cancels, Clear releases on save. Reject bare typing keys, warn about reserved combinations and preserve the previous binding on registration failure. |
| Mouse | Show button and required modifier. Clearly state when the original button action also reaches the app. Hide remap/consume until separately qualified. |
| Touch | Show phase, supported directions and count only when supplied. Allow “Unknown” for source. Do not infer finger count from scroll. No global selector based on local evidence. |
| Conflicts | Show competing rule, scope and winner. Provide Reveal Rule, Change Trigger or Narrow Scope. Flag likely macOS Hot Corner or Dock interactions as possible conflicts. Never claim detection of every other app's binding. |
| Target | Local app picker, HTTPS address with visible host or confirmed Shortcut selection. Require review for linked external actions. Test does not browse or run a Shortcut. |

**Two kinds of test**

- **Practice here** uses a local event view or simulated display. Label the source as In FLOW or Simulation. It cannot promote a provider to global support.
- **Test on Desktop** starts a 15-second, visibly indicated rehearsal. Suspend live FLOW dispatch for its duration and cancel pending recognizers. Do not interrupt running external work. Ask the user to finish any active workflow first. Switch to the target app. A passive panel shows the match or last unmet condition. End via menu bar, button or timeout. Escape works while a FLOW control has focus. Never install a broad keyboard listener just for Escape. Restore the prior pause state unless the user pressed Pause during the test. Pause always wins. Require a fresh trigger.

Always show “FLOW actions are off during this test. Other apps may still respond.” Show distinct stages **Received → Recognized → Matched → Would run**. Only an explicit live invocation can report **Ran**. Report the last stage reached with a specific explanation.

| Situation | Example interface copy | Recovery |
|---|---|---|
| No events | “No pointer movement reached FLOW during this test.” | Check access or try inside FLOW. Avoid declaring hardware unsupported from silence. |
| Too quick | “You stayed for 210 ms. This rule needs 350 ms.” | Try again or adjust dwell. |
| Missing attribution | “Movement detected. This Mac didn’t identify the device.” | Choose Any Pointer explicitly or keep the rule disabled. |
| Profile excluded | “Paused for this app.” | Show the exclusion and allow an intentional edit. |
| Inherited rule | “Browsing has no binding here. Default would open Notes.” | Create an override or disable inheritance. |
| Partial access | “FLOW can move windows in this app only after you allow access.” | Explain the specific target and the system setting for this OS. |
| Success | “Safari matched Browsing. Quick Tools would open. No action ran.” | Enable Rule, Edit or Done. |

## 4. Screen states

Reuse existing data while refreshing. For slow operations show a small progress indicator with a label after 250 ms. Announce persistent failures inline, preserve drafts and offer a concrete recovery. A missing permission, absent device, unsupported API and untested combination must have different messages.

| Screen | Normal and empty | Loading | Error or unavailable |
|---|---|---|---|
| Overview | Running state, profile, usable rule count, device summary, access needs, up to three optional recent outcomes. Empty offers Create First Rule. | Show last known state as Checking. | Show affected count, reason and Review. Keep Pause available. |
| Gestures | Input filter, search, saved rules, selected inspector. Empty offers Add or Clear Filters. | Refresh capability badges without losing selection. | Show blocked rules with reason. Bad config opens recovery. |
| Editor | Draft, preview, scope, action, Test. Empty prompts Choose Input. | Checking binding or target availability. | Keep prior live rule until valid save. Link to conflict or access. |
| Test Gesture | Last observed facts and why. Empty explains how to start. | Waiting with countdown and Stop. | Timeout, cancellation and access loss have distinct outcomes. |
| Devices | Connected, remembered and unknown source rows with current capabilities. No device offers keyboard or menu route. | Discovering, with refresh. | Preserve disconnected mappings. Offer explicit relink after reconnect. |
| Profiles | Default, user profiles, automatic rules, pinned state and inherited changes. Empty custom list offers Duplicate Default. | Preview effective bindings. | Resolve collisions before switch. Missing app gets Relink. Default cannot be deleted. |
| General | Login, appearance, HUD, backup, import, export, reset and uninstall help. Fresh install uses system appearance. | Validate file before diff. | Invalid import leaves current settings untouched. Disable unsupported options with reason. |
| Permissions | Group by task and target with current status. Empty reads “No extra access needed.” | Recheck on activation. | Denied, restricted and unknown remain distinct. Show unaffected alternatives and never loop prompts. |
| Diagnostics | Provider health, OS support, last test, opt-in short session and redacted export preview. Empty is healthy. | Gathering checks. | Mark missing results unknown. Export failure keeps preview. |
| Automations · later | Ordered steps, then optional graph, run preview and stop. Empty offers one trigger + one action. | Validating graph. | Highlight cycle, invalid step, timeout or permission boundary. Disable Run until valid. |
| Extensions · later | Declarative local packs, provenance, requested actions, disable and remove. Empty offers Inspect File. | Verifying format and compatibility. | Reject unknown actions, malformed files or executable content. Unsupported packs remain inactive. |

## 5. Transient surfaces

| Surface | Presentation and behavior |
|---|---|
| Menu bar | Native monochrome template symbol, accessible label includes state. Popover 312 wide, height by content. Running/Paused/Needs Attention, profile, active count, device summary, Pause or Resume, Quick Tools, Open FLOW, Settings, Diagnostics, Quit. When paused disable dispatch and explain until resumed. |
| Quick Tools | 320 wide, 2–5 rows with app names and icons, opened beside pointer and clamped to visible frame. Capture source context before opening. Click or Return invokes, arrows navigate, Escape or outside click dismisses. Empty opens Configure. Missing items stay visible with Relink. |
| HUD | Passive, ignores pointer, never activates or changes profile. Up to 320 wide, 900 ms default, coalesce repeated updates. Respect display bounds, optional off or errors only. Never the sole report of a failure. |
| Flow Pad · trial | Visible focusable panel about 320 × 224. Accept a fresh gesture only after appearing. Offer labeled buttons and keyboard equivalents. On cancellation or focus loss discard incomplete gestures, never auto-fire. |
| Command palette · later | 540 wide, max 440 tall, grouped actions, profiles and settings. Search locally. Show scope and access requirements. Empty offers Clear Search. No script evaluation. |
| Appearance · later | Settings subpage with a local preview of HUD, accent, placement, feedback and optional haptics. Restore Defaults. Omit unavailable haptics or explain the condition. |

## 6. DesignSystem target

Keep it a Swift package target with **Tokens**, **Components**, **Previews**, **Resources** and **Tests**. Native controls own focus rings, selection colors, disabled contrast, toolbar sizing and material. Raw values below are fallback swatches and preview references. Map semantic roles to dynamic macOS colors first.

| Primitive light / dark | Semantic role | Component application |
|---|---|---|
| #FFFFFF / #171719 | content surface | Editor background |
| #F5F5F7 / #232326 | secondary surface | Group backgrounds and local preview |
| #1D1D1F / #F5F5F7 | primary label | Rule name and critical copy |
| #3478F6 / #5B91FF | Flow Blue accent | Preview stroke, decorative highlight, selected region with shape |
| #1559CA / #5B91FF | readable blue text | Custom inline action on the reference surfaces |
| System secondary label, separator and focus colors | supporting text, divider and focus | Metadata, split boundaries and keyboard navigation |
| System green, orange, red plus symbol and phrase | success, attention and failure | Status rows and errors |

Calculated swatch contrast using the [WCAG luminance reference](https://www.w3.org/WAI/WCAG20/Understanding/contrast-minimum.html) as a design check. Original light blue on white is 4.07∶1 and white on the dark accent is 3.03∶1. For ordinary text target at least 4.5∶1. The proposed text blue reaches 6.34∶1 on white and 5.82∶1 on the light secondary surface. Dark-mode blue reaches 5.92∶1 on the dark background. Recheck rendered controls and materials. Native button styles are the default.

Use system text styles, with 26 pt reference page titles, 17 section titles, 14 emphasized row titles, 13 body and 12 metadata. Use monospaced digits for timing. Spacing steps 4, 8, 12, 16, 20, 24, 32. Reference row heights 32 simple and 48 two-line, growing with content. Use a subtle 8 pt radius only for grouped previews. Use SF Symbols with text equivalents and fallbacks.

| Reusable view | Inputs and interaction contract |
|---|---|
| StatusLabel, CapabilityRow | Status, localized reason, scope and optional remedy. Text and icon announced together. No false Ready while probing. |
| RuleRow, ProfilePicker | Effective rule or profile summary, inherited and pinned flags, enabled state. Selection distinct from activation. Native context menu mirrors keyboard commands. |
| InputPreview, EdgeRangeEditor | Diagram type, selected region and normalized progress. Expose equivalent numeric fields and text. No raw hardware handles. |
| ShortcutRecorder, TimingField | Focused editing, validation, cancel, reset and accessible value. Delegate registration to runtime. |
| ActionPicker, PermissionNotice | Filtered action descriptors, requirements and callbacks. No permission prompts on render. |
| MatchExplanation, ConflictNotice | Ordered match steps, blocked reason, target ID and Reveal. Remain usable without color or animation. |
| EmptyState, RecoveryRow, ImportReview | Message, consequences, primary recovery and secondary cancel. Omit unavailable actions from activation order. |
| HUDContent, QuickToolsList | Read-only presentation values and explicit selection callback. Window ownership stays in the app. |

Every interactive component needs normal, hover, pressed, focused, selected, unavailable and failed previews where applicable. Hover cannot be required to discover a command. Disabled components need an adjacent accessible explanation. Aim for 120–160 ms state changes and 180 ms popovers when custom motion is necessary. Use immediate updates under Reduce Motion and opaque surfaces under Reduce Transparency.

## 7. Design acceptance

- Verify keyboard-only creation, rehearsal, save, undo, pause, resume and delete. Use Command-N for new rule in Gestures, Command-F search, Command-S save, Command-comma settings, Command-W close and Command-Q quit. These are local app commands. Any global pause chord is explicitly chosen.
- VoiceOver should announce the active profile, input scope, status and remedy. Announce only significant transitions in Test Gesture. Provide a list alternative to every diagram or future graph. Follow [Apple accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility).
- Review 760 × 520, 900 × 600, 1140 × 740 and 1440 × 900 with light, dark, increased contrast, larger text, long translations and right-to-left layout. Physical left/right gestures keep their real direction.
- Test disconnected displays, blocked permissions, empty lists, corrupted profiles, lost focus, reopened windows and paused startup. Make sure the HUD never steals input. No analytics charts, decorative gradients or disabled future-feature pages.

These are proposed specifications. No rendered application or accessibility pass is claimed.
