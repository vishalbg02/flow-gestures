# FLOW native design preview

**Archive of earlier designs.** For the current app see the [README](../../README.md) and [guide](../Guide.md). Links to logs and raw reports in this archive point to local files that are not published.

[FLOW 0.12.0 first launch and controls](Personal-0.12.0/README.md)

[FLOW 0.11.0 profiles and Quick Tools](Studio-0.11.0/README.md)

[FLOW 0.10.0 session checks and interface](Readiness-0.10.0/README.md) · [FLOW 0.9.0 Quick Tools and recovery](Recovery-0.9.0/README.md) · [FLOW 0.8.1 keyboard and accessibility](Access-0.8.1/README.md)

[FLOW 0.8.0 menu controls and full screen](Controls-0.8.0/README.md)

[FLOW 0.7.0 precision and reliability](Precision-0.7.0/README.md)

[FLOW 0.6.1 guided setup and exclusion review](Setup-0.6.1/README.md). [FLOW 0.5.9 everyday testing and source packaging](Everyday-0.5.9/README.md). [FLOW 0.5.5 repeated gestures and device changes](Reliability-0.5.5/README.md). [FLOW 0.5.4 physical results, gesture review and session controls](Progress-0.5.4/README.md). [FLOW 0.5.3 center turn and menu panel](Center-0.5.3/README.md). [FLOW 0.5.2 physical practice, selected changes and manual runs](Check-0.5/Trial/README.md). [FLOW 0.5.1 gesture check, trial and release evidence](Check-0.5/README.md). [FLOW 0.4.2 practice feedback and app previews](Turn-0.4/Coach/README.md). [FLOW 0.4.1 two-turn guide](Turn-0.4/Lesson/README.md). [FLOW 0.4.0 Inward turn, tools and replay results](Turn-0.4/README.md). [FLOW 0.3.1 movement results and automated comparisons](Movement-0.3.1/README.md). [FLOW 0.3.0 capabilities and remaining gates](Studio-0.3/README.md). See [0.2.0 controls and hardware checks](Controls/README.md) for earlier results. Physical actions are opt-in.

24 December 2026 · Apple silicon · macOS 27.2.1

The local SwiftUI app uses the approved [design](../../Design/FLOW.html) and [brand assets](../../Design/Brand). The browser prototype stays separate from the native runtime. The app renders a set of animated Bézier curves in SwiftUI Canvas. It pauses the animation when the window becomes inactive, respects reduced motion, and lets the ribbon settle after 3.6 seconds at rest.

## Ways to try gestures

The [Compare gestures screen](Inward-Turn/README.md) runs generated finger paths through two different motion rules. Open it from Overview or the Compare link on a side edge. The [completed self-paced trial](../../TrackpadLab/Evidence/P0q/README.md) is archived. There is no need to repeat it to explore the native app.

**Test gesture** replays a movement in the UI. Dragging the illustration takes over the simulation. The arrow keys adjust the selected level while the illustration has focus. The preview never sends audio, brightness, media or pointer commands. A physical slide is a separate test.

**Guided test** opens the [self-paced guide](../../TrackpadLab/Evidence/P0q/README.md). Start teaches Confirm and Skip through two examples before connecting the built-in trackpad helper for eight physical movements. The app measures unwanted previews and unintended confirmations separately. It saves summaries and retries to `~/Library/Application Support/local.flow.studio/Practice/` after completion. It does not save raw touch streams. A small trial in FLOW cannot qualify cross-app behavior.

Free practice uses the selected profile and edge. Activation and sensitivity changes made in Gestures apply per edge and profile. The editor's general trackpad settings supply defaults. Physical free practice and the guided comparison require the app to remain active. Switching away, pausing or closing ends practice. The explicit live Quick Tools picker is independent of rehearsal.

## Verification of the first native build

- [Automated checks](Tests.log) cover 17 logic tests and five native layout, asset and synthetic session tests. All passed.
- [Dark](Gestures.png), [light](GesturesLight.png), [compact](GesturesCompact.png) and [guided](Test%20Gesture.png) images are offscreen SwiftUI renders from the layout tests. Native window chrome and inactive control tint may differ in an active window.
- The first native build opened on this Mac. A live replay moved the simulated volume from 68% to 52% during observation. Visual review found a truncated wordmark in a source PNG. Regenerating the PNGs from the approved SVGs and rechecking the native layouts resolved it.
- The packaged helper reported one built-in device, started and stopped without errors, and returned zero contact frames during a locked-screen probe. This is a lifecycle check only.
- The [local release build](Build.log) passed strict signature verification and the packaged icon and PNG files matched their sources. The signature is ad hoc. No distribution or notarization is claimed. See [build hashes](Build.sha256).
- Two [six-step runs](../../TrackpadLab/Evidence/P0o/README.md) matched all four completed deliberate slides. All four fresh-key pointing actions still triggered. The [timed guide](../../TrackpadLab/Evidence/P0p/README.md) left too little reading time. The [self-paced build](../../TrackpadLab/Evidence/P0q/README.md) passed 32 automated tests. Live dragging remains unverified.

## Reproduce

From the project root, run `swift test` to verify the test suites. Set `FLOW_RENDER_DIR` to an existing writable folder to export the layout test renders. Quit the local application before running `./Scripts/build.sh`. Launch `.build/FLOW.app` normally for Gestures or run `open .build/FLOW.app --args --guided-test` from a cold start for the guide. The user starts physical input explicitly.
