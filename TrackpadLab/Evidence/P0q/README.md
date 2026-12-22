# P0q · Self-paced confirmation

**Completed 20 December 2026 at 14:57:51 UTC.** The four completed slides matched their intended direction and were confirmed. Two of four pointing movements opened previews and both were confirmed. Both involved a fresh Option press. Neither held-key pointing action opened a preview. Seven retries had no detections. Volume and pointer filtering stayed disconnected.

The first two responses took 11.733 and 11.247 seconds. Both would have exceeded the previous three-second limit. The four remaining responses took 0.531 to 1.713 seconds. These are response times after previews opened, not recognition latency. All six previews were confirmed. The task labels make two confirmations incorrect for this exercise. The summary cannot explain why someone chose Confirm or estimate everyday error rates.

**Decision.** Retire repeated confirmation trials. Keep the guide for optional practice. Test a different gesture shape in simulation and keep live control off. See [inward turn](../../../Documentation/Native-Preview/Inward-Turn/README.md).

Run `shasum -a 256 -c evidence.sha256` and `python3 check.py | diff -u verdict.txt -` in this folder to verify the archived record. The [audit](check.py) checks task order, direction, timing labels, decision consistency and totals against the saved summary. It cannot replay raw trajectories. See [results](verdict.txt).

## Protocol

The [timed guide](../P0p/README.md) left too little time to read. This version keeps the same eight physical movements and removes the deadline for responding to a preview. The key timing rule applies only once the user starts each movement. There is no limit on reading a preview.

Start opens two unscored examples. The first teaches Confirm or Return and the second teaches Skip. A mistaken choice shows a hint. Trackpad capture starts only after both examples. The optional **Try the buttons only** path ends after the examples and never starts the helper.

During the physical run, an opened preview disconnects the helper. The next movement reconnects it after the user decides. Movements without previews advance automatically. After three minutes idle between movements, the app pauses capture and offers Resume without discarding previous scores. Switching away, stopping, sleeping or closing the window still ends practice. Volume, tool launches and pointer filtering remain disconnected.

The app saves completed runs as `~/Library/Application Support/local.flow.studio/Practice/self-paced-<UUID>.json`. Version 3 uses `timeoutMS = 0` for no preview timeout. Skip is stored as `dismissed`. Compare confirmed directions, missed slides, unwanted previews, false confirmations, response times, retries and retry detections. Guidance explicitly tells the tester which decision to make. Even a perfect run would establish only that the guided interaction worked.

## Verification

All 32 [automated tests](Tests.log) passed. A simulated full session used six response delays of over 400 seconds with an in-memory report. The [start view](Start.png) and [compact preview](Confirmation.png) are offscreen renders. The [local build](Build.log) passed strict signature verification. From the project root, verify `shasum -a 256 -c TrackpadLab/Evidence/P0q/Build.sha256`.

On this Mac the packaged app completed two examples-only runs, one using Return and Skip, the other Confirm and Skip. Neither produced a physical report. The subsequent physical run reached all eight prompts.
