# FLOW on Homebrew

## Source formula for the first public release

The planned Homebrew route is an optional third-party tap that compiles the [source release](Source-Release.md) on Apple silicon. The private repository and development builds remain private during qualification. No public install command is available today.

Run these from a clean repository checkout.

```sh
./Scripts/test-source-release.sh
./Scripts/prepare-source-release.sh --draft
```

From the same reviewed checkout, run `./Scripts/check-source-snapshot.sh /path/to/output` before sharing a candidate. This rebuilds the expected files from HEAD and compares the complete directory, including the formula, with no execution of candidate files. It checks consistency with the local checkout. Publisher identity and license approval are separate checks.

The second command prints the local output folder containing a source archive, checksum, commit ID and `Formula/flow-macos-source.rb`. The source archive uses the committed tree. The formula builds the app locally with Xcode and places it under its own Homebrew prefix. The `flow-macos` launcher opens that copy. `flow-macos --version` reads its packaged version without opening a window. The test checks the generated formula with Homebrew’s parser. It then installs a separate temporary copy of Homebrew, creates a local test tap, substitutes a file URL for the archive, and runs install, test and removal. It checks the launcher, signatures and a settings fixture. Only the temporary Homebrew copy sees the tap and test installation. Homebrew may fetch its own test dependencies.

To exercise an upgrade as well, pass a trusted earlier source release commit with a lower version. The script executes the build scripts and formulae from both commits. For the 0.5.7 to 0.5.8 trial use

```sh
./Scripts/test-source-tap.sh f6c3aed
```

Use Homebrew’s standard Swift flags when building from source. This keeps the Homebrew build sandbox in place and avoids starting a second Swift package sandbox inside it. The packaging script collects that release executable with `--package-release`. Ordinary builds continue to use Swift Package Manager directly.

For a release candidate, review the license and public destination, then run `./Scripts/prepare-source-release.sh --stage`. Staging requires a nonempty root license file and creates only local outputs. Check the tag, exact archive filename and SHA-256 against the reviewed release. The local tap uses a nonstandard prefix and does not test downloading from a public URL. A public source release, public tap and installation, upgrade and removal tests on a clean Mac remain outstanding.

## Optional prebuilt cask

The older cask below is a separate path for a trusted, signed and notarized app. It is outside the zero-fee source launch. Keep its existing signature and Gatekeeper checks. No cask, tap or release has been published by these scripts.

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
