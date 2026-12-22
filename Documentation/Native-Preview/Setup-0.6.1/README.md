# Setup and app exclusions

FLOW 0.6.1 · build 19 · Apple silicon · macOS 27.2.1

## Set up a turn

Choose **Settings → Run guided setup → Try trackpad edges**. In the preview, select an edge and try either direction. The illustration shows where the turn starts. The example runs through FLOW's gesture matcher with no helper, device writes or action dispatch. The review lists the exact changes. Cancel keeps existing rules. Save changes Default activation and leaves custom app overrides in place.

<img src="SetupTurns.png" width="490" alt="Right edge turn in the dark appearance with directional preview buttons">

[Light appearance](SetupTurnsLight.png)

The recommended draft must match every simulated intended gesture, trigger no simulated ordinary movements and pass the interruption and follow-up checks. If an app still has an issue, setup directs the user to Gesture check for individual review. An existing configuration with qualifying turns gets its own preview. A pin or subsequent rule change prevents opening a stale recommendation.

## Review exclusions

<img src="ExclusionReview.png" width="490" alt="Review showing two applications that would lose their exclusions">

Check changes identifies the original app name and bundle identifier when editing, renaming or removing a profile would remove an exclusion. Keep all exclusions restores the whole set without discarding unrelated edits. If the result would exceed 100 profiles, nothing is restored by that button. The user can change the draft or restore individual exclusions. Deliberate removal requires acknowledgment in the editor. Changing the draft resets that acknowledgment.

## Optional pointer stabilization

While stabilization is enabled, FLOW checks the event tap and Accessibility status periodically and before releasing a level preview. A failed check clears the pointer lease, pending level and current gesture, then turns stabilization off. FLOW does not request access automatically. The simulated checks cover revocation during a slide, filter failure, cancellation on lift and eligibility of the next contact. Actual permission revocation, a separate mouse and pointer behavior on other Macs remain unqualified.

## Verification scope

The [everyday test](../Everyday-0.5.9/README.md) remains user-started. The last session was deliberately stopped after 123 seconds. No new physical trial is part of this update. The images above are native previews with test data. Real-world accuracy, broader hardware and OS support and independent onboarding checks remain open.

Checks on code commit `438d6b5` included

- 322 debug and 304 optimized XCTest cases, all passing. These suites overlap.
- 50 of 50 intended gestures, zero of 170 unintended matches, 120 of 120 interruptions blocked and 120 of 120 follow-up slides matched on the saved rules.
- 42,640 recording replays across five profiles and 13 simulated keyboard conditions, drawn from 656 public recordings. Zero proposals or preview frames. The extended generated side-turn set matched 32,999 of 33,000 noisy curves.
- A locally installed 0.6.1 app with verified ad hoc signatures and eight matching bundle files. The settings, previous settings and partial report were byte-identical across the update. The guide opened without starting capture.
- A reproducible source archive, seven rejected changes to the snapshot, 322 passing tests from unpacked source and a local Homebrew tap installation. A separate trial upgraded from 0.5.9 to 0.6.1, tested the launcher and signature and removed both builds. Fixture settings survived.

Reproduce with `./Scripts/verify-local.sh`, `./Scripts/test-source-release.sh` and `./Scripts/test-source-tap.sh 935406c`. Use a trusted checkout and see the [previous report](../Everyday-0.5.9/README.md) for simulation limits.

See [free source packaging](../../Planning/Source-Release.md) and [Homebrew](../../Planning/Homebrew.md) for the distribution route. Public distribution still requires licensing, artwork review, public download verification and a clean Mac installation. No Mac App Store submission is planned.
