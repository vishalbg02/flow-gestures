# FLOW 0.13.0 · Learn on your own trackpad

Choose a gesture and watch its path. Press **Try right edge** to start reading the built-in trackpad. A dot follows your finger. Instructions change as you move, and the guide marks a gesture complete only after the selected gesture matches on lift. To use it for real, select **Turn on gestures…** and review the controls you want to enable.

<img src="SetupTurnsLight.png" width="680" alt="Learn FLOW with six gesture choices and a right-edge practice button">

Practice works with the active profile. The live session stops before you practice. No audio, brightness, playback, pointer filtering or Quick Tools actions run during a lesson. FLOW stops listening on success, a change of focus, leaving the page, or after three minutes. Retry at your own pace. Contact coordinates are never written to disk.

## Haptics

On supported trackpads, the bend gives a light cue. Completing the selected practice gesture gives a different tap. Live volume and brightness gestures also tick as the displayed level changes. Disable **Haptics** on the lesson screen or choose a level pattern in **Settings → Feedback**. Fresh personal profiles enable haptics. Saved choices take precedence.

FLOW uses [AppKit feedback patterns](https://developer.apple.com/documentation/appkit/nshapticfeedbackmanager/feedbackpattern). The tests capture cue requests for the turn, success, cancelled practice, disabled sound and haptics turned off. They cannot establish the physical sensation or strength on a particular Mac.

## Everyday controls

Choose an edge on the diagram for its instructions. **Try it** opens the corresponding lesson. The last live action remains visible after stopping the session, until a new session or relaunch. Enable Sound directly from Controls, with confirmation for an active gesture session.

<img src="ControlsClean.png" width="760" alt="Controls with an animated edge map, movement instructions and a Try it button">

The menu puts device controls first. Expand **Gesture guide** for the trackpad diagram.

<img src="MenuDark.png" width="305" alt="Compact menu with device levels, playback, Quick Tools and gesture guide">

## Verification

- Swift tests passed in debug (461) and release (433). Six lessons were checked against all six input types. The process tests exercise the reader, recognition, cancellation, successful lift and helper shutdown with a test process and isolated output.
- The minimum inward bend stays at 5.5% of the relevant dimension. Subtracting two rounded coordinates could reject a movement right on the boundary. Across 119 starting positions, two edges, two directions and two bend shapes, matched paths improved from 556 to 952 of 952. All 952 cases one millionth below the boundary stayed blocked.
- All 93,000 generated jittered curves matched on lift. With the single-profile default, 656 public recordings under 13 key conditions produced no previews or proposed actions across 8,528 replays. All 384 transformed positive controls matched on lift, and all 384 extra contacts blocked them.
- Offscreen session checks passed 148 intended attempts, 484 negative checks, 384 interruption checks and 384 subsequent recoveries.
- These are deterministic tests. Public recordings are useful for catching unwanted matches. They do not provide a labeled sample of this user's inward turns, a physical success rate, or a trained model.

## Open-source comparisons

[OpenGestures](https://github.com/01wil/OpenGestures/blob/a53017dc289366031b6fc68ca8909b6fb500a177/Sources/OpenGestures/Onboarding.swift) illustrates live contact feedback. [Slidr Free](https://github.com/YuriGao/slidr-free/blob/66965376f5743d9a6fe8cc28b55985af06baef13/Sources/SlidrFreeApp/OnboardingView.swift) checks recognized gestures during setup. FLOW makes this step optional and checks the specific gesture selected. [SlideSense](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/Model/SlideEngine.swift) handles dropped frames differently for taps and slides. [EdgeControl](https://github.com/leecdiang/EdgeControl/blob/fbac05829d7ad295fbd7a1ce3830abdb35b5219a/EdgeControl/Gesture/GestureEngine.swift) checks the initial contact location. FLOW retains its existing first-contact rule and discards interrupted actions before a fresh start.
