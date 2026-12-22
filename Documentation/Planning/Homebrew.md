# FLOW on Homebrew

**Status** Local packaging is ready for a release rehearsal. The source repository is private. The tap and the release URLs below are proposed locations. Public installation requires a publicly downloadable signed asset and a public tap. No cask, tap or release has been published by these scripts. Installation will work only after launch qualification and publication.

| Item | Proposed location |
| --- | --- |
| Project | https://github.com/vishalbg02/flow-macos |
| Tap | https://github.com/vishalbg02/homebrew-flow |
| Cask in the tap | `Casks/flow-macos.rb` |
| Fully qualified cask | `vishalbg02/flow/flow-macos` |
| Release tag and ZIP | `vX.Y.Z` and `FLOW-X.Y.Z-arm64.zip` |

The [template](../../Packaging/Homebrew/flow-macos.rb.in) describes an Apple silicon app with a macOS 15 minimum. That is the current build floor. Confirm real compatibility before offering installation. The package checks both binaries, the minimum OS version and the identifier used to quit FLOW. If the final project URL, bundle identifier, chip support or OS floor changes, update the template, checks and documentation together.

## Test offline

Start with a current, locally built ad hoc copy. Run from the project root.

```sh
./Scripts/test-homebrew.sh "$PWD/.build/FLOW.app"
```

The test makes a temporary ZIP, extracts it, compares the payload and signatures, checks SHA-256, then evaluates the draft in a small [Ruby simulation](../../Packaging/Homebrew/check-draft.rb). It uses system Ruby and also Homebrew’s portable Ruby if installed under the usual Apple silicon prefix. When /opt/homebrew/bin/brew is present, the [native loader test](../../Packaging/Homebrew/check-loader.rb) parses the generated file with Homebrew and checks the URL, version, checksum, architecture, OS floor and artifacts. Developer mode is scoped to the test process. The test rejects missing credentials, ad hoc release signatures, invalid versions and mismatched packaging metadata. It checks that no new publishable files remain. The simulation does not run the Homebrew installer, create a tap, test Gatekeeper or perform a real upgrade.

## Release order for maintainers

1. Complete the [launch checklist](Launch-Features.md), including physical input and supported hardware checks. Confirm control of both repositories, the final bundle identity and release version. Protect the tap as executable code. Keep the approved owner and exact repository names in the template.
2. Follow [release preparation](Release-Preparation.md). The release operator must sign both the helper and app with the approved Developer ID Application certificate, obtain notarization, and staple the ticket to the app. Complete the independent validation and release review first.
3. Set the approved public `FLOW_RELEASE_TEAM` and `FLOW_RELEASE_IDENTITY` in the shell. Give the packaging command the absolute path of the finished, stapled app.

   ```sh
   ./Scripts/prepare-homebrew.sh --package "/absolute/path/to/FLOW.app"
   ```

   The command checks the signing identity, nested signatures, notarization and stapled ticket before packaging and again on the extracted copy. It writes a versioned ZIP, a SHA-256 sidecar and `Casks/flow-macos.rb` to `.build/homebrew/vX.Y.Z/`. An existing version directory blocks replacement. The digest covers the final downloadable ZIP. Changing any byte requires a new review and a new version for previously published releases.
4. After publication approval, attach that exact ZIP and checksum to the GitHub release for the matching tag. Download the public asset on a clean validation Mac and verify it against the original checksum. A GitHub source archive cannot substitute for the app ZIP.
5. Review the generated cask in a private test copy of the tap. Confirm the GitHub URL, token, digest, macOS and processor requirements, and removal behavior. Run Homebrew’s actual cask checks and test clean installation, launch, permissions, an upgrade from the previous supported build, and uninstall on the validation Mac. Check that earlier preferences and practice data survive. Verify Gatekeeper without disabling quarantine.
6. Only after those checks and approval, publish the generated `Casks/flow-macos.rb` in the tap. Keep the template and Ruby test harness in the development project. Smoke-test the fully qualified command below on another clean Mac before announcing it. For future releases publish the new asset first, then update the tap. Never replace an old download in place.

## Commands for users after publication

Review the tap and cask before installing. Homebrew’s [tap trust guidance](https://docs.brew.sh/Tap-Trust) recommends trusting the specific item. The fully qualified command avoids a short-name collision.

```sh
brew install --cask vishalbg02/flow/flow-macos
```

If you already have a manually installed copy, export your profiles, quit it and move the older app aside first. Keep only one running copy. Avoid force-overwriting an existing installation. Use Homebrew to upgrade the Homebrew-managed app. Save your work in FLOW and quit before upgrading or uninstalling.

```sh
brew update
brew upgrade --cask vishalbg02/flow/flow-macos
```

To remove the managed app, disable Open at login in FLOW and quit the app, then run the following command.

```sh
brew uninstall --cask vishalbg02/flow/flow-macos
```

The cask requests a normal quit of FLOW and leaves preferences, profiles and practice reports in place. It contains no forced termination, permission reset, cleanup of user data or post-install script.

[Homebrew Cask Cookbook](https://docs.brew.sh/Cask-Cookbook) · [Third-party taps](https://docs.brew.sh/Taps)
