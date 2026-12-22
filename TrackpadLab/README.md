# FLOW Trackpad Lab · P0

A native macOS experiment for **one-finger physical right-edge slides**. This folder is independent of the future FLOW project. The lab uses a dedicated local development certificate. The private interface was exercised on one Apple silicon Mac with macOS 27.2.1 and the 27.3 SDK. No release or distribution qualification is implied.

[Results and limitations](Evidence/RESULTS.md) · [Research plan](../Documentation/Planning/Physical-Trackpad-Edges.md)

## Run

Open the installed [FLOW Trackpad Lab](<.build/FLOW Trackpad Lab.app>) on this Mac. For a fresh build use `./build.sh` after quitting the lab, or `./build.sh --stage` for a separate staged bundle. The script uses Xcode, Python 3 and OpenSSL 3. See [protocol 4 evidence](Evidence/P0c/README.md) for local signing details. A normal launch opens paused. The developer option `--args --trial` begins a visible manual trial immediately.

**Configurable activation (default).** Click Start for Option + slide across Finder, Safari and TextEdit. Before starting, the lab also offers Shift, Control, Command or the previous 500 ms hold. The choice lasts for this app session. During the modifier test, the floating guide shows the current modifier state. The lab saves only step summaries to `modifier-latest.json` and `modifier-UUID.json`. The pointer is free and volume control is off. See the [modifier test](Evidence/P0n/README.md).

**Cross-app hold test.** Select Hold 500 ms. Click Start and follow the floating guide. Finder, Safari and TextEdit take turns in front. Each block contains eight paused pointer moves and four hold + slide gestures. Voice and sound cues are unnecessary. Volume control and pointer filtering stay off. Reports are saved as `cross-hold-latest.json` and `cross-hold-UUID.json`. See the [cross-app protocol](Evidence/P0m/README.md). Choose Other tests for the activation comparison.

**Activation comparison.** Click Start and follow the in-app instructions. The 32-step foreground protocol compares single slide, tap + slide and hold + slide without opening a pointer filter or an audio controller. Results use `activation-latest.json` and `activation-UUID.json`. See the [protocol and audit](Evidence/P0l/README.md). Choose Other tests for edge detection.

**Edge detection.** Click Start and follow the 30 prompts in the foreground. Cursor movement is expected. Audio control and pointer filtering stay off. Each attempt is scored under 27 combinations of starting zone, travel and hold time. Local reports use `probe-latest.json` and `probe-UUID.json`. See the [passive comparison](Evidence/P0k/README.md). Choose Other tests for the previous protocols.

**Hold comparison.** Click Start and follow the prompts in the foreground. The lab rotates 80, 120 and 150 ms across 21 ordinary actions, six cued slides and six natural flicks. One setting controls stabilization per attempt. All three score each contact independently using the same samples and safety checks. Audio control stays off. Reports are saved locally as `hold-latest.json` and `hold-UUID.json`. See [comparison protocol](Evidence/P0j/README.md).

**Slide speed and palm test.** Choose Speed test. Click Start and follow the prompts for ten ordinary controls and 18 vertical slides. The lab checks timing over a fixed distance. Pointer stabilization is enabled and volume writes are disabled. The speed mode uses an additional contact-size estimate in memory. It saves local per-attempt summaries in `speed-v2-latest.json` and `speed-v2-UUID.json`. See the [speed retest](Evidence/P0i/README.md) and [initial protocol](Evidence/P0h/README.md).

**Quick flick supplement.** Launch the stopped app with `open ".build/FLOW Trackpad Lab.app" --args --fast-check` for six fast attempts with no audio control. The results prefix is `speed-fast-`. Choose Full run to return to the 28-step test.

**Right-edge stress test.** Select Speed test, then 20-step test. Click Start and follow the prompts. Keep the lab in front. Direction-aware pointer stabilization is on by default. Both variants leave volume alone. The first 18 actions test ordinary contacts in the physical edge strip. The last two check deliberate slides in each direction. Clicks and drags remain live. A prompt asks you to put the pointer over the diagram before taps, drags and scrolling. Lift to release the filter. Reports are saved locally as `direction-stress-latest.json` and `direction-stress-UUID.json` in the results directory. See the [direction-aware test](Evidence/P0g/README.md) and [previous hold-only results](Evidence/P0f/README.md). Uncheck Pointer stabilization for the [observation-only variant](Evidence/P0e/README.md) with the separate `stress-` file prefix.

**Everyday test.** Choose Everyday test from the stress screen. Click Start and return to ordinary work. A two-second settling period is followed by a ten-minute observation of contacts on the built-in trackpad. The lab can run behind other apps or minimized. There is no pointer event tap, audio adapter, gesture monitor, automatic app switching or permission prompt in this mode. Right-edge holds and slide detections are counted using the regular recognizer. Use Stop or close the window to end early. The report is saved separately in `~/Library/Application Support/FLOW Trackpad Lab/everyday-latest.json` with an `everyday-UUID.json` copy at stop. The previous guided report stays intact. See the [everyday test record](Evidence/P0d/README.md) for how to interpret the totals.

**Guided test.** Choose Guided slides to switch modes. Click Start and follow the floating window. Each of Finder, Safari and TextEdit takes focus for a down/up pair. Finder then hosts center and center-to-edge controls, followed by at least 20 seconds of ordinary use with five single-contact starts and one multi-contact sequence. A separate optional test checks concurrent mouse movement. Capture stops before the sleep prompt. Choose Sleep from the Apple menu and wake the Mac, then use Resume after unlocking for a new Finder pair. The app links that report to the main run. Skips remain unverified.

**Real output changes.** Once a held edge stroke is recognized, the guide follows movement in the prompted direction in small increments up to four points below the initial level. It checks each change before the next and restores at the end of a pair or on stop when the route, mute state and expected level still agree. If output is unavailable the test is meter-only. No audio writes occur during ordinary pointing or the mouse test. The manual mode has a separate five-point range. Check your volume if restoration cannot be verified.

**Pointer control.** macOS may require the user to authorize control. The app pauses for setup if it cannot create an active movement filter. Test without stabilization is an explicitly degraded diagnostic path. Never treat it as a pointer-control pass. The filter requests mouse-moved events only. It requires an identified internal trackpad sender, a confirmed target and a valid hold. In stress modes the filter is independent of the prompt, including during ordinary actions. The app records suppressed movement so accidental interference is visible. A short lease expires after 75 ms without a fresh frame. Unknown senders, clicks, scroll events, drags and keys are never suppressed. If the app loses focus to a different target it interrupts the step. The hardware sender mechanism uses undocumented functions and may stop working after a system update. Revoke the lab's optional permission in macOS Privacy & Security after testing if desired.

**Scoring.**  Observed clicks and extra contacts invalidate the current attempt. Clicks are not intercepted, so other apps can still respond. Use a safe desktop. The guide repeats misplaced, early or interrupted attempts and saves their counts separately. If the timer expires, partial results remain available. Every stopped guided run also writes an individual guide-UUID.json in the results directory. Completed-step scores alone cannot establish real-world accuracy.

### Manual lab (optional)

1. Leave output volume off. Choose an edge width. The latest calibration default of 12% excludes the top and bottom 10% of the physical pad. Leave **Hold for 150 ms** on for the guarded version. Turn it off to compare direct slides.
2. Click **Start 2-minute trial**. With **Keep on top** enabled, click a different app or switch with Command-Tab. Check that Background frames increases while moving one finger.
3. Lift every finger. Place one finger in the highlighted strip at mid-height. With hold enabled the strip starts orange. Hold still until it turns green, then slide vertically and lift. For the next try begin with a fresh contact. Test on a clear desktop or an empty document as normal pointer behavior continues.
4. **Stop** or Command-period while FLOW has focus ends the session. Closing the window quits. The trial also ends on timeout, helper failure, system sleep, display sleep or session resignation. Do not test while the computer is locked.
5. For results see `~/Library/Application Support/FLOW Trackpad Lab/latest.json`. Copy only this aggregate report before the next trial if needed. The file is replaced on each start. A normal launch without starting a trial leaves the previous report on disk. During testing, use Farthest start to check the largest starting X reached and Reach for the largest X seen anywhere in a stroke. Both are session maxima, not the last touch. At 12% width, X must start at or above 88% and Y must start within 10–90%.

### Measurement protocol

Run separate trials per foreground app, edge width, hold mode and purpose. Record deliberate attempts, actual direction, visible behavior and any accidental activations manually. The recognizer cannot know user intent.

- Start with three upward and three downward deliberate strokes. Separate lift-offs. Run a separate negative-only trial covering ordinary pointing, center-to-edge movement, dragging, scrolling, pinching and resting thumbs.
- Progress to 30 labeled intended attempts per app (15 each direction) plus 100 negative attempts per app. Proposed P0 threshold is at least 29 correct, no duplicates, zero false activations, no interference and at most 3 pt of pointer drift. Test Finder, Safari and an editor separately. Matched totals alone do not prove correctness.
- Frames are samples, not actions. Edge starts are provisional. Up/down count first recognition, even if a later change cancels the same gesture. Cancelled and recognized counts can overlap. Non-touch phases explain why singles and multiples need not sum to total frames.
- Background means the lab was inactive when a sample was processed. The guided report stores the three predefined target labels only. AppKit counters count generic gesture events observed through the two event monitors only. No assumption is made that every app forwards AppKit touches.
- Drift is the maximum sampled straight-line displacement from contact start during recognized slides. The second value uses the recognition point instead. Sampling may miss peaks, and another device moving the pointer can contribute. Manual mode leaves all movements untouched. Guided mode can suppress built-in movement as described above.

### Optional audio trial

In the separate Manual lab, the checkbox is off initially. Enabling it before a trial permits a real output change only on an unmuted, writable audio route above 6%. Slide down first. Changes are limited to one percentage point per write, 90 ms minimum spacing and at most 5 points below the starting level. The baseline is the ceiling. Stop requests restoration only if the same route, mute state and last level still agree. A crash or an external adjustment may leave a lower level. Verify the output after testing. No media keys or haptics are posted.

### Checks

- `./build.sh` runs deterministic replay and limit checks, including ordinary input, interruptions, coverage and synthetic activations.
- `python3 Evidence/P0d/check.py /path/to/everyday-report.json` checks the ten-minute report.
- `python3 Tests/Lifecycle.py` exercises startup, a stop command, parent pipe closure and restart on actual hardware. Run it only with the trial stopped.
- `".build/FLOW Trackpad Lab.app/Contents/Helpers/ContactSource" --probe` runs one second of aggregate-only built-in contact observation.
- `.build/audio-check` probes audio eligibility read-only. Only the explicit `--attenuate-and-restore` option drives a synthetic downward slide through the real volume adapter and verifies the level before and after restoring it.

## Data and limitations

A separate unprivileged helper dynamically loads Apple's private MultitouchSupport framework. The [OpenMultitouchSupport ABI reference](https://github.com/Kyome22/OpenMultitouchSupport/blob/15c6bb0c6a2d2858559493a28ab23f7ac58648a3/Framework/OpenMultitouchSupportXCF/OpenMTInternal.h) informed our local prefix layout. The helper requires exactly one built-in device, never walks multiple contacts by a guessed stride and stops on invalid active coordinates. Changes to a private ABI can still break or crash it.

Contacts across the built-in surface are processed transiently. Data moves through an anonymous pipe, with no tracking files, network service, keyboard observer or login item. Local reports contain step outcomes, timing, counters, state, settings, two coarse horizontal calibration maxima and maximum displacement. The orange ring shows the current or last starting point in memory and disappears on stop. The report and application can be removed after quitting. Do not distribute the local development binary as a signed release.
