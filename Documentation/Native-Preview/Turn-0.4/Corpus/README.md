# Public trackpad replay for FLOW 0.4.0

21 December 2026 · [Installed build](../README.md) · [Checks by source](summary.log) · [File results](results.tsv) · [Constructed controls](controls.tsv)

**No source in this search labeled a real one-finger movement that starts on a physical side, travels toward the center and then turns vertically without a lift.** There are useful recordings of other motions. The tests below measure how often those paths match the side rules. They cannot estimate real intended-turn recognition or a population false-activation rate.

## Search and provenance

The [25 GitHub repository searches](queries.tsv) returned 1,009 unique repository names in the pages retrieved. A broad filter on names, descriptions and selected README queries retained 690 candidates. The [tree scan](trees.tsv) checked filenames and sizes from 688 available trees. The remaining two repositories were empty. This was a search for relevant data and fixture formats, not a code review of every repository or an exhaustive search of all public data. Additional sources included public pull requests and the [ChromiumOS archive](https://chromium.googlesource.com/chromiumos/platform/touchpad-tests/+/2aeb9c0ad1a325a1665c12964f623571d74daa00/).

[Source manifest](../../../../Scripts/TraceSources.tsv) lists the repository, pinned revision, source path and hash. Data-only downloads stay in the ignored build directory. For ChromiumOS the digest covers sorted log names and SHA-256 digests of their bytes. No third-party app, build script or test code runs.

| Evidence group | Files | Side starts | Interpretation |
| --- | ---: | ---: | --- |
| Source identifies physical input or a recording session | 305 | 28 | SlideSense, Sidl, OpenGestures, Dexterity, Retouch and three physical trackpad-gestures samples. Includes partial sessions and one idle file. |
| Linux event logs with device axes | 245 | 69 | ChromiumOS and evemu. Hardware and drivers differ from this Mac. One log is a zero-finger click. |
| Clearly synthetic or hand-authored | 24 | 2 | GestureFire, even-more-gestures and four trackpad-gestures examples. |
| Mixed, transformed or uncertain provenance | 82 | 25 | Includes Edgy, TrackpadKit, mac-gestures, Glidex, aerogrid and smaller fixture sets. No claim that these are all physical recordings. |
| Total | 656 | 124 | 52 files had at least one side start. |

- [SlideSense PR 2](https://github.com/shashvat1965/slidesense/pull/2) contributed [a recorded stream](https://github.com/shashvat1965/slidesense/blob/bbe2152b8313599c5f737fa5e2c6da3abd44516b/Tests/SlideSenseCoreTests/Fixtures/edge-slides.jsonl). Its final contact is incomplete. Some slides reverse before release.
- [Sidl](https://github.com/shresthaoshan/sidl/blob/2089f00dd1796b704835ae556c428db04c9144c8/Tests/SidlTests/FixtureTests.swift) describes seven hardware fixtures. [Dexterity](https://github.com/OlehDemishev/dexterity/tree/8ead7194241957c0938935e9b479e2ec5271b041/Kit/Tests/DexterityCoreTests/Fixtures/touches) labels Magic Trackpad captures, including pointer movement and parts of one long contact. [Retouch](https://github.com/maesil-9/retouch/tree/013e1d530203f2a4c1888bb48c3e06499ca54c97/Recordings/negative) provides everyday input from built-in and external trackpads.
- [Edgy’s inward swipe](https://github.com/garavitgabriel/edgy/blob/ddb4ff25fd53b93ad6d526efc2753cbde7c019fd/Tests/GesturesTests/Fixtures/inward-swipe-right.json) is a single horizontal leg. The expected result is system handoff. [OpenGestures](https://github.com/01wil/OpenGestures/tree/a53017dc289366031b6fc68ca8909b6fb500a177/Tests/RecognizerTests/Fixtures) has separate horizontal swipes and a vertical slide.
- [Skipped Linux logs](skips.tsv) include 122 ChromiumOS entries and 10 evemu entries. Reasons include mouse data, duplicates and insufficient coordinate information. Opaque device reports, pointer-only datasets and paths without timestamps were excluded from physical replay.

## What was measured

Each file starts with a clean LiveRouter. The adapter preserves ordering and timestamps, uses raw contact phases where available, keeps identity changes and multiple fingers, and converts Linux slot axes to normalized upward-positive coordinates. Missing area measurements remain zero. Missing button and key inputs are treated as released. The replay is conservative about missing lifts and never appends a release to a source file. Contact boundaries and counts can vary by upstream API. Files include 52 partial endings, and some contain many movements. The 2,450 observed lifts and 124 single-finger side starts are descriptive counts. They are not independent trials.

The harness compares Slide only with Inward turn on both sides of Default. All other bindings stay unchanged. It does not install the left rule. Only side proposals and side level previews are counted. Sound capability is simulated. The same tables resulted using this Mac’s saved settings and the standard test configuration. No controls, pointer hooks or windows were driven.

**Inward turn produced 0 side proposals and 0 preview frames in 132,280 input frames.** Slide only proposed three actions, including a [ChromiumOS palm log](https://chromium.googlesource.com/chromiumos/platform/touchpad-tests/+/2aeb9c0ad1a325a1665c12964f623571d74daa00/tests/samus-atmel-1.0-1/puneet_palm2.log) whose [upstream validator](https://chromium.googlesource.com/chromiumos/platform/touchpad-tests/+/2aeb9c0ad1a325a1665c12964f623571d74daa00/tests/samus-atmel-1.0-1/puneet_palm2.py) expects near-zero movement. The other two were ordinary vertical-slide examples. A recorded slide in another product can legitimately fail FLOW’s minimum net travel, contact continuity or lift rules.

**Constructed checks** joined two horizontal prefixes (OpenGestures and Edgy) to separate vertical segments (Sidl and SlideSense). Four inward distances, both directions and three time scales gave 96 paths. All 96 produced a single right-edge proposal in the expected direction on lift. Adding another contact just before lift cancelled all 96. These are constructed using recorded or example segments, not 96 filmed or independently recorded turns.

## Repeat

Run `./Scripts/replay-corpus.sh` from the project root. The optional argument is a local settings file for the same Default bindings and axis orientation. The script checks hashes before decoding, writes per-file tables under `.build/TraceSearch` and runs the regression checks. Only the public data files are requested over the network. The local configuration stays on this Mac.

[Swift tests](tests.log) passed 142 cases. The installed binary is unchanged. A real one-finger turn on this Mac still requires the user’s touch. The app’s Test Gesture screen keeps actions disconnected and stores the latest completed summary locally. This check should only be repeated when measuring the physical behavior adds information.
