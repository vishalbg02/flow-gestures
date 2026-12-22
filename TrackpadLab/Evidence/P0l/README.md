# P0l · Single slide, tap + slide and hold + slide

## Physical run · 18 December 2026

[Saved report](trial.json) · [Results by attempt](verdict.txt) · [Checksums](evidence.sha256)

**Hold + slide performed best on recognition and had the fewest false activations.** All methods produced at least one false activation. Keep P0 open. This foreground run does not justify enabling pointer or volume control.

| Method | First in-zone match | Completed match | False activations | Median time to recognition on matches |
| --- | --- | --- | --- | --- |
| Single slide | 4/6 | 4/6 | 3/14 | 423 ms |
| Tap + slide | 3/6 | 5/6 | 2/14 | 320 ms |
| Hold + slide | 6/6 | 6/6 | 1/14 | 1,051 ms |

All 32 prompts finished in 170.2 seconds, with 5,119 frames, five retries, no skipped steps and no stale samples or signal gaps. No method returned a wrong direction on its assigned prompts. Two ordinary retries added no false activations. The other three retries were on the first two tap + slide steps. The lab recorded no volume writes or filtered movements. Code signature, source and binary checksums, and identical latest and per-run reports were verified. The helper stopped after completion.

- **Single slide** missed two downward gestures. Movement crossed 2.5% of height after 104 and 112 ms, before the 150 ms hold. Two paused movements and one tap-then-point action produced false activations.
- **Tap + slide** triggered on both ordinary tap-then-point actions. The only completed miss was step 21. The first touch lasted 470 ms, above the 250 ms tap limit. The guide recorded the second stroke but the detector retains a gap only for an eligible first tap. Its missing gap stays flagged. The [original audit](original-check.py) grouped this under [controls](original-verdict.txt). The revised audit reports gap coverage separately. No scores or attempts changed.
- **Hold + slide** falsely triggered on step 11. The user was asked to pause before pointing up. The detector armed at 504 ms, movement crossed 2.5% at 560 ms and detection occurred at 608 ms. The other paused pointing action crossed at 232 ms. Only one of these two challenges actually passed the 500 ms threshold.

The palm check included an extra contact and a press/drag, so it cannot isolate palm rejection. Several requested short slides were as long as the longer ones. Timing is measured from initial touch on matched prompts, including user reaction to the visual cue. The three groups use different gestures and small samples. The next decision is whether a roughly one-second interaction is acceptable. If so, prioritize passive hold testing against repeated long pauses before considering live filtering.

## Design

Protocol 13 is a foreground observation on the built-in trackpad. All three recognizers process the same samples with no prompt or direction label. The guide groups contacts into individual actions. It saves summaries on this Mac, with no raw touch traces. The cursor moves normally. Taps and clicks pass through to macOS. A positioning step before tap sequences, drags and scrolls keeps the pointer over the lab. The test has no audio controller or pointer filter.

All methods use the outer 12% of the physical right edge, exclude the top and bottom 10%, check vertical direction and require at least 6.5% vertical travel after activation. A click, extra contact or palm veto blocks recognition. The settings are experimental.

| Method | Activation rule |
| --- | --- |
| Single | Existing 150 ms settling period with no cue. |
| Tap | A light touch lasting 25–250 ms with at most 3.5% normalized movement, a lift and a second touch after 35–500 ms. The second start must be within 6% of pad width and 10% of pad height of the first. The second slide can start immediately. |
| Hold | Hold still for 500 ms until a green arrow appears, then slide with the same finger. |

The first 14 prompts include rest, tap, sideways motion, drag, two-finger scroll, palm contact, double tap, tap then sideways motion, and ordinary pointing up and down with no requested pause, a long pause or a preceding tap. The remaining 18 prompts rotate method order over short slides, longer slides and requested flicks, once up and down per method in each group. Speed is prompted, without a measured speed cutoff.

For intended gestures, each method is evaluated on its own six prompts. All three share the same ordinary actions. Median recognition time starts at the first touch, including the tap and lift for a pair. Movement coverage is independent of detection. The guide accepts a broader pair timing window than the tap recognizer to preserve misses. An in-zone retry remains visible in the report. A misplaced first contact has a separate aggregate count. Attempts are isolated, so spontaneous pairing across actions in daily use is outside this study. These observations cannot establish cursor stability or a real-world false activation rate.

## Verification

[Build checks](build.txt) · [Checksums](build.sha256) · [Signing](signing.txt) · [Helper lifecycle](helper.txt) · [Audit](check.py)

Run `python3 Evidence/P0l/check.py Evidence/P0l/trial.json` from TrackpadLab after archiving a run. Checks cover report integrity, coverage, the contact stream and disabled controls. Recognition quality is reported separately.
