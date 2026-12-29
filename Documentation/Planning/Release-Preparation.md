# FLOW release preparation

These commands build a local evaluation candidate or inspect an already signed candidate. They never launch FLOW or use a Developer ID private key. Only `notarize-release.sh` without `--dry-run` sends anything to Apple. The current Swift package has no external dependencies. Run from the FLOW project root with the macOS toolchain installed.

## Rehearse locally

```sh
./Scripts/prepare-release.sh --dry-run
./Scripts/test-prepare-release.sh
./Scripts/test-notarize-release.sh
```

The dry run builds from a fresh snapshot in a new `.build/releases/prepare.*` directory. It reuses the development packaging script in that isolated directory. The app and helper receive ad hoc signatures and hardened runtime checks. Your installed app and regular `.build/FLOW.app` remain untouched.

The test suite uses fake public signer values. It checks missing and invalid team or certificate data, the source and bundle manifests, refusal of ad hoc signatures in both release modes, existing preflight rejection, symlinks and a replaced helper. Tampering tests use a disposable copy. No test requires a real certificate.

## Prepare for a signing operator

Use a clean checkout of the intended source revision on the build Mac. Record the operating system, architecture, Xcode and Swift versions. The packaging script builds for the host architecture. Repeat qualification for each supported architecture.

Set `FLOW_RELEASE_TEAM` to the expected 10-character uppercase Developer ID team and `FLOW_RELEASE_IDENTITY` to the full 40-hex-digit SHA-1 certificate fingerprint used as the macOS signing identity selector. Obtain both public values from an independently verified release record. No private key or password belongs in these variables.

```sh
./Scripts/prepare-release.sh --stage
```

Record the printed stage path. The folder contains the release inputs, build log, `Sources.sha256`, `BeforeSigning.sha256`, `ExpectedSigner.txt` and a locally signed `FLOW.app`. This step checks the format of both values. It does not establish that a usable certificate exists. Verify the two manifests before handing the app to the signing operator. Replace the sample path below with the path printed by the script.

```sh
stage="$PWD/.build/releases/prepare.EXAMPLE"
(cd "$stage/source" && shasum -a 256 -c ../Sources.sha256)
(cd "$stage" && shasum -a 256 -c BeforeSigning.sha256)
```

The source snapshot and manifests support reproducible build steps. Timestamps, toolchains, paths and signatures may affect binary hashes. Keep the manifests alongside the release record. Signed and stapled artifacts need new hashes.

## Verify before distribution

After separate authorization, the operator signs the helper first and then the outer app with the expected Developer ID Application identity, hardened runtime and secure timestamps. Keep a separate working copy of the original stage. Maintain the release environment values from the approved record. Run these checks from the matching source revision.

```sh
./Scripts/prepare-release.sh --check-signed "/absolute/path/to/FLOW.app"
```

This checks code integrity, the expected bundle metadata and artwork, the exact certificate and team on both code objects, and the native signature’s hardened runtime and timestamp. The certificate requirement covers all architectures. The existing release preflight checks runtime, team and local notarization evidence per slice. The notarization step below runs it at the end. To repeat it on a stapled app

```sh
./Scripts/prepare-release.sh --verify "/absolute/path/to/FLOW.app"
```

## Notarize and staple

This needs an Apple Developer Program membership. Save the credentials once in the keychain under a name of your choice. The tool asks for them, so they stay out of the command line and shell history.

```sh
xcrun notarytool store-credentials flow-notary
```

Keep the release environment values set, rehearse, then submit the signed app.

```sh
./Scripts/notarize-release.sh --dry-run --profile flow-notary "/absolute/path/to/FLOW.app"
./Scripts/notarize-release.sh --profile flow-notary "/absolute/path/to/FLOW.app"
```

The dry run checks the signature and builds the archive, then removes it. It contacts nobody and does not test the keychain profile. The real run uploads a ZIP of the app to Apple and waits up to an hour. It staples only when Apple reports **Accepted** and the app is unchanged, then checks the ticket with `stapler`, Gatekeeper with `spctl` and the release preflight. The result, Apple's log and the before and after hashes stay in `.build/notarize/submit.*`. After a timeout, use the printed submission ID to check the result. Package the stapled app with `prepare-homebrew.sh`, because the submitted ZIP has no ticket.

A failed check blocks distribution. Offline checks cannot establish current revocation status, ticket stapling on the final distribution container, Gatekeeper acceptance, or a successful clean install and upgrade. Validate the exact final artifact on supported Macs, review permissions and the [private API release conditions](Physical-Trackpad-Edges.md), and retain the hardware and usability evidence from the [launch checklist](Launch-Features.md).

## Continuous integration

[ci.yml](../../.github/workflows/ci.yml) builds, tests and packages an ad hoc app on pushes to main and on pull requests. It has read-only access and no secrets. It does not sign, notarize, publish or download the test recordings. Hardware checks, the recorded corpus, the source release rehearsal and Homebrew checks still run locally with the scripts above and `verify-local.sh`.
