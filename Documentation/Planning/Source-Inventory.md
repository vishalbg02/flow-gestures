# FLOW 0.20.0 source inventory

Updated for the app at `6bd757d`. Use this inventory when deciding what can be distributed and when investigating missing functionality on another Mac. The root license and artwork permissions remain open. This inventory does not grant redistribution rights.

## What ships

| Component | Origin and build | What to review |
| --- | --- | --- |
| FlowCore, Flow, XCTest targets | [Swift package](../../Package.swift), Swift 6 toolchain in Swift 5 language mode | No external Swift package dependency. Review changes to the manifest and all tracked Swift sources before staging. |
| ContactSource | [C helper](../../TrackpadLab/Sources/ContactSource.c) compiled with Apple Clang, CoreFoundation and system C headers | The helper credits [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) for the leading field layout. Review the original reference and applicable notice requirements before publication. |
| Optional stabilization | [Pointer.swift](../../TrackpadLab/Sources/Pointer.swift) shared by a relative symlink at `Sources/Flow/Pointer.swift` | Keep exactly one in-tree target. The archive checker verifies the link before unpacked builds. |
| Icon and ribbon | [Brand directory](../../Design/Brand) with one ICNS, four PNGs and four SVGs | The app copies the ICNS and PNGs. The snapshot also includes editable SVGs. Confirm the rights to each asset and how the logo and name may be reused independently of the code license. |
| Packaging | [Build script](../../Scripts/build.sh) and [Info.plist](../../Resources/Info.plist) | Ad hoc or local certificate signatures provide local integrity checks. The generated [Homebrew formula](../../Packaging/Homebrew/flow-macos-source.rb.in) accompanies the archive separately and compiles locally. |

The source snapshot includes the build guide and any allowlisted license and notice files present at the recorded commit. The full repository also has lab history, design material, documentation and replay tools. Publishing the repository exposes more than publishing a reviewed source snapshot. Review history and historical evidence separately before any visibility change.

## System dependencies

FLOW uses SwiftUI, AppKit, Foundation, Combine, UniformTypeIdentifiers, CoreGraphics, ApplicationServices, Carbon, ServiceManagement, Security, CryptoKit, CoreAudio, AudioToolbox, IOKit and Darwin from the system SDK. The private interfaces below have no stable compatibility guarantee. FLOW looks them up at runtime. Apple frameworks are not redistributed.

| Capability | Runtime interface | Qualification needed |
| --- | --- | --- |
| Physical contact input | MultitouchSupport | Built-in and external device identity, sensor size, two trackpads at once, packet layout, termination and sleep or wake on each advertised OS |
| Brightness | DisplayServices | Internal display readback, target changes and missing symbols |
| Keyboard light | CoreBrightness KeyboardBrightnessClient | Built-in keyboard identity, fade readback and missing symbols |
| External monitors (off by default) | IOAVService DDC/CI | EDID matching, timing, value range, two identical monitors and sleep |
| Keys, zoom and desktops | CoreGraphics events, Mission Control shortcut settings | Accessibility access, held modifiers, keyboard layouts and changed system shortcuts |
| Arrange and switch windows | Accessibility, window list | Apps that limit window size, full-screen windows and several windows of one app |
| Media | MediaRemote | Supported player responses, stale state, loss of player and restoration |
| Pointer stabilization | CoreGraphics event tap and dynamic HID sender lookup | Accessibility access, identification of the built-in device, another mouse, dragging and permission revocation |

## Data and external services

- **Testing** uses a [pinned public trace manifest](../../Scripts/TraceSources.tsv). Downloaded input stays under the ignored build directory. The [corpus report](../Native-Preview/Turn-0.4/Corpus/README.md) distinguishes hardware recordings, synthetic examples and uncertain sources. Keep raw recordings out of releases and review their individual licenses before any redistribution.
- **Settings and practice** stay local. The shortcut recorder only captures a key combination while its field has focus. The chosen physical keys stay in this Mac’s preferences and are excluded from profile exports. Profiles may include app names, identifiers, links or Shortcut names. Both recipe formats share app IDs, triggers and delays. Version 2 also shares expected action names. Treat configuration, backups, exported workflows and practice reports as personal data. Use fictional fixtures for bug reports.
- **Updates** are installed by hand. Settings → General → Updates asks GitHub for the latest public release only when you choose Check for updates, or at most once a day at launch after you turn that on. It is off by default. FLOW sends no settings or identifiers, and GitHub sees the IP address. While the repository is private or has no release, the check says that it could not compare this copy. See the [source guide](Source-Release.md).
- **Actions** can open websites, other apps and Apple Shortcuts. Inspect the selected destinations and any external actions performed by a Shortcut. A local FLOW rule can still invoke a service that uses the network.

## Dependency and license review

Reviewed 29 December 2026 against the proposed Apache License 2.0. This is an engineering inventory, not legal advice. The owner still has to choose the license. No LICENSE file has been added.

| Item | License | In the app or source archive | Effect on Apache 2.0 |
| --- | --- | --- | --- |
| Swift packages | None used | No | None |
| Swift runtime and Apple frameworks | Apple SDK terms, provided by macOS | Linked, not copied | None on FLOW's own code. The private frameworks remain a compatibility and distribution risk under any license. |
| SF Symbols | Apple terms, drawn by the system by name | Names only | None while no symbol is exported into artwork or used in the logo |
| [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) | MIT, © 2019 TakutoNakamura | ContactSource.c follows its contact field order. The struct is written separately. | Compatible. Add its copyright and permission notice to NOTICE or a third-party notices file to be safe. |
| [SlideSense](https://github.com/shashvat1965/slidesense) | MIT | Design comparison only, according to the planning notes | Compatible. A notice is needed if any code was copied. |
| FLOW ribbon, icon and wordmark | No external source recorded. No embedded fonts or images in the SVGs | Yes | Owner must confirm authorship. Apache 2.0 section 6 grants no trademark rights, so state separately how the name and logo may be used. |
| Homebrew, Python, Ruby and Xcode | Their own terms | No, build and test tools | None |

**Test recordings.** `TraceSources.tsv` holds repository names, commits, paths and hashes. `replay-corpus.sh` and `replay-recordings.sh` download the recordings to the ignored `.build` directory. GitHub reported these licenses on the review date.

| License reported | Repositories |
| --- | --- |
| MIT | slidesense, evemu-devices, edgy, Glidex, sidl, swipekey, taptap, TrackpadKit |
| GPL-3.0 | OpenGestures, dexterity, mac-gestures, retouch |
| AGPL-3.0 | even-more-gestures |
| None found | GestureFire, aerogrid, trackpad-shortcuts |
| Repository no longer available | BetterGlideTool, trackpad-gestures |
| Not checked | Chromium OS touchpad-tests |

No recording is tracked in Git or included in the source archive. Never commit or redistribute them, including normalized copies. Recordings with no license or from a missing repository carry no permission to redistribute, and future runs may fail to download them.

**Result.** Nothing found in the shipped files blocks Apache 2.0. Before adding the license, the owner should

1. confirm that all code and artwork is their own work or used with permission, including generated material, and that no GPL or AGPL code was copied while adapting the recording formats. This review compared stated origins, not every line of code.
2. keep the OpenMultitouchSupport notice in [NOTICE.md](../../NOTICE.md).
3. decide the terms for the FLOW name and logo.
4. review screenshots and old commits before making the repository public, because history is published too.

## Support status

| Environment | Evidence |
| --- | --- |
| Apple silicon, built-in trackpad, macOS 27.2.1 | Development build, local replay and partial physical observations. Everyday use and independent testing remain incomplete. |
| macOS 15 and 26 | macOS 15 is the deployment minimum. Neither version has passed the full qualification plan. |
| Magic Trackpad and external monitor brightness | Implemented with simulated tests only. No support claim until tried on real devices. |
| Intel and other pointing devices | No support claim. The helper accepts trackpads only. |

Before distribution, follow the [release checks](Source-Release.md#before-publication) and the [hardware qualification plan](Feasibility.md). Keep the free source path independent of future prebuilt signing work.
