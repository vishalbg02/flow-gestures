# Contributing to FLOW

FLOW is open source under the [MIT license](LICENSE). By contributing, you agree that your work is shared under it. Check the [source inventory](Documentation/Planning/Source-Inventory.md) before proposing new dependencies, recordings or bundled assets.

## Start with a reproducible case

Use a Mac with Xcode, Swift 6 and Python 3. Run `swift test` first. Save regression cases in `Tests/FlowCoreTests` for matching and rules, or `Tests/FlowLayoutTests` for native behavior. Use a temporary settings location and fictional app IDs. A synthetic input test should verify the action on lift, cancellation after a second finger and recovery on the next valid stroke.

Use `./Scripts/verify-local.sh` for integration checks. The first run downloads pinned public test inputs. It includes offline decision timing, renders and a read-only device inventory. Check the [replay limitations](Documentation/Native-Preview/Turn-0.4/Corpus/README.md). Preserve the distinction between generated input, public traces and deliberate gestures from a real person.

If packaging changed, run `./Scripts/test-source-release.sh` on the committed tree. On Apple silicon with Homebrew in its standard location, `./Scripts/test-source-tap.sh <older-commit>` rehearses an upgrade in another prefix. These checks can fetch build dependencies. They leave the normal Homebrew installation and personal settings in place.

## Review a change

Describe the visible effect, affected profiles, permission changes, recovery path and actual test results. Include the macOS version and chip family for native failures. For UI changes, inspect compact and wide layouts with both light and dark backgrounds. Use fixture data in screenshots.

Keep physical tests user-started. Name any proposed change to sound, display brightness, windows, playback or pointer behavior before testing on someone else's Mac. Stop a trial on unwanted interaction and keep its status partial. Report misses, duplicates, false activations and total attempts separately.

## Conduct and privacy

Give specific, respectful feedback about behavior and code. Keep personal details, harassment and discriminatory language out of discussions. Raise sensitive concerns through [private reporting](SECURITY.md). Remove unrelated names, device identifiers, screenshots, paths and user data from reports.

For security concerns, follow [private reporting](SECURITY.md). Do not include contact recordings, real settings or signing material in commits.
