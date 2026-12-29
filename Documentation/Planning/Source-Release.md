# FLOW from source

FLOW is a native macOS trackpad utility. This build targets Apple silicon, macOS 15 or later, and a built-in trackpad. Magic Trackpad and external monitor support have not been tested on real devices. Compatibility outside the tested Mac is still under evaluation. FLOW uses private macOS frameworks for physical contact input and some hardware controls. macOS updates can affect those features.

## Build a reviewed copy

Install Xcode with a Swift 6 toolchain and select it for development. From the extracted source directory run

```sh
swift test
./Scripts/build.sh
codesign --verify --deep --strict .build/FLOW.app
open .build/FLOW.app
```

The build script compiles the app and contact helper and gives this local build ad hoc signatures. A valid local signature checks bundle integrity. It does not authenticate a publisher. Only build code you trust. Leave macOS security protections enabled.

## Try a gesture

1. Select **Try right edge** in the welcome screen. Touch the middle of the right edge with one finger. Move left about 1–2 cm, turn up or down about 2 cm without lifting, then lift. Practice leaves volume, brightness and playback unchanged.
2. Choose another gesture to see its path. With the default profile, hold **Option** before touching the top or bottom edge for a turn, or before a double tap. Start whenever you’re ready. For a turn, move about 1–2 cm toward the center, then slide left or right about 2 cm and lift. Even with an older profile, you can keep Option down between top and bottom turns. Keep Option down until you lift after the turn or second tap. Side turns need no key. Saved profiles may use different rules.
3. On supported trackpads, a tick marks the turn. The default **Strong** pattern confirms a successful practice gesture with two pulses. Switch **Haptics** off in the lesson or adjust the pattern in **Settings → Feedback**.

Choose **Open Controls** after practice. Take the optional **App tour** or skip it. Select **Turn on gestures** and review which actions to enable. Include sound for volume and mute. Pointer stabilization is optional. Pause from the menu bar or return to **Learn FLOW** to practice again.

**Settings → Feedback → Volume and brightness** controls how edge gestures and slider drags work. **Live** adjusts the level as you move and leaves the last change in place if interrupted. **On lift** waits for a completed gesture or drag. Changing this setting during a gesture session stops the session. Return to Controls to restart it.

## Upgrade or remove FLOW

Quit FLOW from the menu bar first. Keep your previous build until you have checked the replacement. macOS may ask for permissions again after an upgrade.

- **Direct build** — Check published releases on GitHub or with **Settings → General → Updates**. Launch checks are off until you turn them on. Review the new source, verify the archive checksum, then repeat the build steps above in a new directory. To uninstall, remove your copy of `.build/FLOW.app`.
- **Homebrew source formula** — If you installed through the tap, run `brew upgrade flow-macos-source` and reopen with `flow-macos`. To uninstall, run `brew uninstall flow-macos-source`.

Local settings and any earlier reports live in `~/Library/Application Support/local.flow.studio/`. Keep this folder for upgrades and recovery. Deleting it discards these files.

## Release policy

The planned publication route is a free public GitHub source release and an optional Homebrew tap that compiles this source on the user's Mac. There is no Mac App Store submission, paid membership requirement for source publication, or hosted service dependency. A source snapshot is a private rehearsal until the owner approves a license and the public release. Redistribution rights depend on the license included with the released version.

The draft archive includes the Swift package, tests, helper, build script, artwork, this guide and applicable root license and notice files. Personal reports, repository history, the full lab, build outputs and private release material are excluded. The package contains a relative source link to the shared pointer implementation. Use an archive extractor that preserves symbolic links.

## Before publication

1. Review the source, notices, artwork rights and license. Verify the archive against its recorded commit and the SHA-256 file. A checksum alone cannot establish publisher identity.
2. Rebuild and run the tests on the supported Macs. Qualify gestures, device changes, permissions, upgrades, recovery and uninstall.
3. Check the generated formula against the exact version and asset, then exercise installation, upgrade and removal through a clean test tap. Test the launcher and confirm the previous user's settings survive.
4. Publish only the reviewed source snapshot and approved release files. Keep private Git history and local diagnostic files out of the public repository.
