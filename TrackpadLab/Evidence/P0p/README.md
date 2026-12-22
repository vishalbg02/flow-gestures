# P0p · Preview and confirmation

**Completed 20 December 2026 at 14:47:45 UTC.** All four slides produced previews in the correct direction. Three expired after 3,008, 3,008 and 3,007 ms. One was interrupted after 2,944 ms. No slide was confirmed. The tester reported that three seconds was too little time to read the prompt and they did not try to confirm. This run cannot establish whether Return worked or whether confirmation reduces mistakes.

Both fresh-key pointing actions opened unwanted previews that expired. Neither held-key action opened a preview. There were zero unintended confirmations, one retry and zero retry detections. The zero audio and pointer fields reflect disabled paths. The report cannot distinguish the causes of an interruption. The [self-paced guide](../P0q/README.md) removes the deadline.

From this directory run `shasum -a 256 -c evidence.sha256` and `python3 check.py | diff -u verdict.txt -` to verify the archived report. The [independent scoring check](check.py) checks the eight saved records, direction, timing labels, decisions and counters without raw input replay. See the [step-by-step results](verdict.txt).

## Protocol

The guide uses the built-in trackpad with FLOW in front. It presents four deliberate slides, two fresh-key pointing movements and two held-key pointing movements. Each category includes equal numbers of up and down movements. All instructions appear in the app. Start connects the helper. Switching apps, pausing or stopping ends the session. No audio writes, pointer filtering or tool launches are connected to these gestures.

On an eligible movement, a detection with Option pressed within 500 ms can propose a preview after lift. The user has four seconds to release the modifier. Once visible, the preview expires in three seconds. The first 200 ms ignore button and Return responses. A new modifier or multiple contacts interrupt a visible preview. A single finger can move the pointer to a button. A decision applies once.

The guide asks for confirmation only on matching slides. It asks the user to let pointing previews expire. The decision logic accepts a confirmation on either task, so the report can count errors. This measures a prompted interaction in FLOW. It cannot show that the recognizer knows the user's intent, that previews are unobtrusive, or that a global Return shortcut would be appropriate.

## Evidence to inspect after completion

The app saves one version 2 file per completed run at `~/Library/Application Support/local.flow.studio/Practice/preview-confirm-<UUID>.json`. Check all eight records. Count correct confirmed directions out of four slides, unwanted previews out of four pointing actions, any confirmations on pointing or wrong directions, retries, retry detections, response times, interruptions, dismissals and expirations. Keep live actions disabled during evaluation.

## Build checks

All 28 [automated tests](Tests.log) passed, including the balanced protocol, timeouts, interruptions, single-use decisions, wrong directions, false confirmations and compact layout. The [start screen](Start.png) and [compact confirmation](Confirmation.png) are offscreen SwiftUI renders. The latter uses fixture data. The local [build](Build.log) passed strict signature verification. Verify the [manifest](Build.sha256) from the project root with `shasum -a 256 -c TrackpadLab/Evidence/P0p/Build.sha256`.

On the packaged app, the accessibility controls changed the simulated readout from 68% to 66% and back. The automation tool returned `noWindowsAvailable` for drag attempts. The Guided test link reopened the eight-step screen with Start available. The tester started the physical run.
