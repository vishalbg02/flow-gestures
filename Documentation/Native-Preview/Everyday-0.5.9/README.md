# Everyday use and turn controls

22 December 2026 · FLOW 0.5.9 build 17 · Apple silicon · macOS 27.2.1

Open **Gesture check → Everyday use test**. The guide waits for Start. Use other apps normally. FLOW ends the check after 30 minutes or saves a partial report when stopped. Controls, shortcuts, pointer filtering and action dispatch stay off. The app selects profiles in memory and keeps aggregate counts, timing, Default method labels and a fixed stop reason locally. No touch paths, keystrokes or app names are saved. Reopen Gesture check to compare the last stopped and full reports with the current Default activation.

<img src="EverydayGuide.png" alt="Start screen with the three steps for everyday use" width="490">

[Example result with one simulated match](EverydayResults.png). The example illustrates the UI. Physical results follow below.

## On this Mac

The approved migration changed Default side edges to inward turns and top and bottom to fresh Option plus turn. It retained custom app rules, tool choices and assigned actions. Undo holds the previous settings. A private local backup preserves both original files. The migration tests exercised three settings scenarios, stale or invalid inputs, six injected save failures and a remaining app-specific conflict.

| Passive check | Duration | Touches | Multi-touch | Minutes with input | Single-touch starts | Matches / previews |
| --- | --- | --- | --- | --- | --- | --- |
| 0.5.6 first partial | 6 min 9 s | 380 | 154 | 7 | Left 2, right 3, top 1 | 0 / 0 |
| 0.5.6 second partial | 10 min 14 s | 489 | 198 | 11 | Bottom 2, top 1 | 0 / 0 |
| 0.5.9 user stopped | 2 min 3 s | 29 | 21 | 3 | None | 0 / 0 |

Each row is an independent partial session. The first two reports predate stop reasons. The second ended at the planned helper replacement with zero completed rotations. The exact cause is unknown. The current passive mode uses a single helper with a 1,805-second limit, while the app ends the check after 1,800 seconds. Early helper termination still stops the test. Live operation keeps the previous 615-second limit. The full physical check is deferred. No false-activation rate or long-session hardware pass can be inferred.

## Automated checks

- The saved configuration went from 20 unintended matches in 170 simulated movements to zero. All 50 intended cases matched. Across five profiles, all 120 interruption cases blocked action and all 120 subsequent slides matched.
- The [public corpus](../Turn-0.4/Corpus/README.md) has 656 recordings. Five profiles and 13 simulated key conditions give 42,640 replays with no proposals or previews. Transformed controls produced 1,920 intended actions on lift, 1,920 blocked extra contacts and 1,920 blocked app switches. These replay counts reuse the same recordings.
- A short gap between two measured inward samples can skip the side lead. Interpolating at 2.5% improved the noisy turn set from 32,995 to 32,999 matches out of 33,000. A separate 30,000-path set improved from 29,996 to 29,999. No prior match was lost. Two misses remain across the combined synthetic set.
- 314 debug and 296 optimized tests passed. Suites overlap. Simulated time crossed both old restart boundaries. A separate fixture ran the C helper loop against a virtual device and clock, including early control-pipe closure. Native package verification checked its ad hoc signatures, bundled files, startup and a read-only inventory of one built-in trackpad.
- The [source rehearsal](../../Planning/Homebrew.md) reproduced the archive and rebuilt it from an unpacked copy. A temporary Homebrew installation tested installation, upgrade from 0.5.7 to 0.5.8 and from 0.5.8 to 0.5.9, package tests and removal with fixture settings preserved. It used local archives and a nonstandard prefix. Public download and clean-Mac compatibility remain untested.
- The optional cask and staging suites passed 9 and 12 checks. Prebuilt distribution still fails seven team, Developer ID and notarization checks. These apply to the prebuilt route. The intended free release is source-first. No repository visibility change or public release occurred.

Run `./Scripts/verify-local.sh` with an optional settings path, `python3 Scripts/CheckTurnVariants.py .build/TraceSearch/replay --extended --additional`, and `./Scripts/test-source-release.sh` on a Mac with Xcode. The last command uses a disposable local Homebrew environment if available. Public licensing and artwork review, live helper rollover, hardware coverage, cross-version upgrades and real user qualification remain open.
