# FLOW 0.13.1 · Practice at your own pace

On a new profile, hold Option whenever you are ready. Start a top or bottom turn, or tap twice at the top right or bottom center. Lift your finger before releasing the key. You can keep the key down between gestures. Volume and brightness on the side edges still work without a key.

<img src="Bottom.png" width="680" alt="Bottom edge practice with the Option key and a path that starts in the center, moves up and turns right">

The key on the practice diagram shows a checkmark while the required key is down. On supported trackpads, a light cue marks a turn or the first accepted tap. A different cue confirms success. Volume and brightness lessons include ticks during movement without reading or writing the system level. Level ticks are spaced at least 70 ms apart within a gesture. Turn off **Haptics** in the lesson to silence all cues.

The optional tour opens on leaving the welcome screen or after your first completed practice if you already had FLOW. **Next** and **Back** take you through the real pages. **Skip tour** and **Finish tour** return to Controls. The **App tour** button starts it again. If you requested activation from practice, review your choices separately before gestures start.

## Verification of build 31

The app and tests were built from commit `6bd757d`.

- Swift tests passed in debug (469) and release (440). The process tests check practice cues with haptics enabled and disabled and verify no action dispatch. The recognizer tests cover pre-held Option, repeated turns, interruptions and saved timed profiles.
- The initial held-key replay exposed a false bottom tap pair in a palm session. The two contacts lasted roughly 8 ms each near the right end of the bottom strip. Held-key taps now require at least 20 ms per contact. Bottom taps in this mode must start in the middle half of the pad.
- Run `./Scripts/check-app-routes.sh` after caching the pinned corpus. The first-launch profile replays 656 traces under 13 keyboard conditions. The intended top-right double tap with Option held matched once on final lift. All other runs produced zero proposals and zero level previews. All 384 transformed turns matched, and the corresponding 384 extra-contact controls were blocked.
- Offscreen session checks matched 148 intended attempts, rejected all 484 negative cases, blocked 384 interruptions and recovered on all 384 follow-ups.
- The installed app exposed the held-key instructions and Haptics switch. The tour returned to Controls on skip and finish and could be reopened. A private source archive rebuilt with all 469 debug tests passing. The isolated Homebrew test installed 0.13.0, upgraded to 0.13.1, verified the launcher and signatures, and uninstalled while preserving test settings. Both builds used local archives.

The keyboard conditions are simulated. These checks cannot establish physical haptic sensation, everyday accuracy, VoiceOver behavior or compatibility on other Macs. Public distribution still needs the [source release checks](../../Planning/Source-Release.md#before-publication).
