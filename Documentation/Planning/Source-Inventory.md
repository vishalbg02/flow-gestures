# FLOW 0.11.0 source inventory

Reviewed against the source tree at `8c8f2c9`. Use this inventory when deciding what can be distributed and when investigating missing functionality on another Mac. The root license and artwork permissions remain open. This inventory does not grant redistribution rights.

## What ships

| Component | Origin and build | What to review |
| --- | --- | --- |
| FlowCore, Flow, XCTest targets | [Swift package](../../Package.swift), Swift 6 toolchain in Swift 5 language mode | No external Swift package dependency. Review changes to the manifest and all tracked Swift sources before staging. |
| ContactSource | [C helper](../../TrackpadLab/Sources/ContactSource.c) compiled with Apple Clang, CoreFoundation and system C headers | The helper credits [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) for the leading field layout. Review the original reference and applicable notice requirements before publication. |
| Optional stabilization | [Pointer.swift](../../TrackpadLab/Sources/Pointer.swift) shared by a relative symlink at `Sources/Flow/Pointer.swift` | Keep exactly one in-tree target. The archive checker verifies the link before unpacked builds. |
| Icon and ribbon | [Brand directory](../../Design/Brand) with one ICNS, four PNGs and four SVGs | The app copies the ICNS and PNGs. The snapshot also includes editable SVGs. Confirm the rights to each asset and how the logo and name may be reused independently of the code license. |
| Packaging | [Build script](../../Scripts/build.sh) and [Info.plist](../../Resources/Info.plist) | Ad hoc signatures provide local integrity checks. The generated [Homebrew formula](../../Packaging/Homebrew/flow-macos-source.rb.in) accompanies the archive separately and compiles locally. |

The source snapshot includes the build guide and any allowlisted license and notice files present at the recorded commit. The full repository also has lab history, design material, documentation and replay tools. Publishing the repository exposes more than publishing a reviewed source snapshot. Review history and historical evidence separately before any visibility change.

## System dependencies

FLOW uses SwiftUI, AppKit, Foundation, Combine, UniformTypeIdentifiers, CoreGraphics, ApplicationServices, Carbon, ServiceManagement, Security, CryptoKit, CoreAudio, AudioToolbox, IOKit and Darwin from the system SDK. The private interfaces below have no stable compatibility guarantee. FLOW looks them up at runtime. Apple frameworks are not redistributed.

| Capability | Runtime interface | Qualification needed |
| --- | --- | --- |
| Physical contact input | MultitouchSupport | Built-in device identity, packet layout, termination and sleep or wake on each advertised OS |
| Brightness | DisplayServices | Internal display readback, target changes and missing symbols |
| Media | MediaRemote | Supported player responses, stale state, loss of player and restoration |
| Pointer stabilization | CoreGraphics event tap and dynamic HID sender lookup | Accessibility access, identification of the built-in device, another mouse, dragging and permission revocation |

## Data and external services

- **Testing** uses a [pinned public trace manifest](../../Scripts/TraceSources.tsv). Downloaded input stays under the ignored build directory. The [corpus report](../Native-Preview/Turn-0.4/Corpus/README.md) distinguishes hardware recordings, synthetic examples and uncertain sources. Keep raw recordings out of releases and review their individual licenses before any redistribution.
- **Settings and practice** stay local. The shortcut recorder only captures a key combination while its field has focus. The chosen physical keys stay in this Mac’s preferences and are excluded from profile exports. Profiles may include app names, identifiers, links or Shortcut names. Both recipe formats share app IDs, triggers and delays. Version 2 also shares expected action names. Treat configuration, backups, exported workflows and practice reports as personal data. Use fictional fixtures for bug reports.
- **Updates** use the public GitHub Releases API on request or by explicit opt-in. GitHub receives the network request. A local checksum comparison cannot establish authorship. See the [source guide](Source-Release.md).
- **Actions** can open websites, other apps and Apple Shortcuts. Inspect the selected destinations and any external actions performed by a Shortcut. A local FLOW rule can still invoke a service that uses the network.

## Support status

| Environment | Evidence |
| --- | --- |
| Apple silicon, built-in trackpad, macOS 27.2.1 | Development build, local replay and partial physical observations. Everyday use and independent testing remain incomplete. |
| macOS 15 and 26 | macOS 15 is the deployment minimum. Neither version has passed the full qualification plan. |
| Intel, external trackpads and other pointing devices | No support claim. The physical helper targets a built-in trackpad. |

Before distribution, follow the [release checks](Source-Release.md#before-publication) and the [hardware qualification plan](Feasibility.md). Keep the free source path independent of future prebuilt signing work.
