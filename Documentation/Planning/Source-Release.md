# FLOW from source

FLOW is a native macOS trackpad utility. This build targets Apple silicon, macOS 15 or later, and a built-in trackpad. Compatibility outside the tested Mac is still under evaluation. FLOW uses private macOS frameworks for physical contact input and some hardware controls. macOS updates can affect those features.

## Build a reviewed copy

Install Xcode with a Swift 6 toolchain and select it for development. From the extracted source directory run

```sh
swift test
./Scripts/build.sh
codesign --verify --deep --strict .build/FLOW.app
open .build/FLOW.app
```

The build script compiles the app and contact helper and gives this local build ad hoc signatures. A valid local signature checks bundle integrity. It does not authenticate a publisher. Only build code you trust. Leave macOS security protections enabled.

## Use and remove

- Open FLOW to configure your edges and practice. Background gestures require explicit activation. Sound and pointer stabilization are separate choices.
- **Gesture check → Everyday use test** measures possible matches in other apps. Pressing Start begins 30 minutes of passive observation. The helper reads trackpad contacts and FLOW checks modifier and button state. The current app selects the profile in memory. Only summary counts, timings, version and Default activation labels are written to the local practice folder. Stop early for a partial report. Reopen Gesture check to view the last completed test and the last stopped test separately. The app indicates which edges saw no starts and whether default activation has changed.
- **Pause** stops gesture handling. Quit FLOW from the menu bar before replacing or removing the app. Keep your previous build until you have verified the replacement. Permission grants can change between locally compiled versions.
- The direct build lives in `.build/FLOW.app`. For a direct build, remove that copy after quitting. Local settings and reports live separately under `~/Library/Application Support/local.flow.studio/`. Keep this folder for upgrades and recovery. Removing it discards your settings and practice history.
- Source builds use manual upgrades. Settings shows the steps for your copy, including upgrade and removal commands when running the Homebrew formula. A local ad hoc signature cannot pass FLOW’s optional trusted publisher check for prebuilt updates.

## Check for updates

Settings can check the public GitHub releases endpoint for the latest stable source version. The optional launch check starts off and runs at most once per day on normal launches. Manual checks work without opting in. GitHub receives the request and IP address. FLOW uses an ephemeral session without stored credentials or cookies, does not send profile or device data, and refuses redirects. Checks are unavailable while the repository is private or has no public release.

When a newer source release is available, inspect its page and select a local archive with **Verify archive**. FLOW compares the size and SHA-256 with the asset metadata without extracting the file. Matching bytes establish consistency with the release metadata. They do not prove authorship or that the code is safe. Review the code before building. No update is automatically downloaded or installed.

## Release policy

The planned publication route is a free public GitHub source release and an optional Homebrew tap that compiles this source on the user's Mac. There is no Mac App Store submission, paid membership requirement for source publication, or hosted service dependency. A source snapshot is a private rehearsal until the owner approves a license and the public release. Redistribution rights depend on the license included with the released version.

The draft archive includes the Swift package, tests, helper, build script, artwork, this guide and applicable root license and notice files. Personal reports, repository history, the full lab, build outputs and private release material are excluded. The package contains a relative source link to the shared pointer implementation. Use an archive extractor that preserves symbolic links.

## Before publication

1. Review the source, notices, artwork rights and license. Verify the archive against its recorded commit and the SHA-256 file. A checksum alone cannot establish publisher identity.
2. Rebuild and run the tests on the supported Macs. Qualify gestures, device changes, permissions, upgrades, recovery and uninstall.
3. Check the generated formula against the exact version and asset, then exercise installation, upgrade and removal through a clean test tap. Test the launcher and confirm the previous user's settings survive.
4. Publish only the reviewed source snapshot and approved release files. Keep private Git history and local diagnostic files out of the public repository.
