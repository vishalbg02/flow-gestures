#!/bin/bash
# Produce the exact ZIP to publish, then render its pinned third-party tap cask.
# Offline only. A dry run can validate the generated file with Homebrew's own parser.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
unset RUBYOPT RUBYLIB
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

block() { echo "BLOCK $*" >&2; exit 1; }
if [[ $# != 2 || ( $1 != --package && $1 != --dry-run ) ]]; then
    echo "Usage: $0 --package|--dry-run /absolute/path/to/FLOW.app" >&2
    exit 2
fi
mode=$1
app=$2
[[ "$app" == /*/FLOW.app && -d "$app" && ! -L "$app" ]] || block "Expected an absolute path to FLOW.app."
[[ -z "$(find "$app" -type l -print -quit)" ]] || block "Bundle contains links."
plist="$app/Contents/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
bundle="$(plutil -extract CFBundleIdentifier raw "$plist")"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || block "Expected a three-part numeric release version."
[[ "$bundle" == local.flow.studio ]] || block "Review the bundle identifier before changing the cask."
[[ "$(plutil -extract LSMinimumSystemVersion raw "$plist")" == 15.0 ]] || block "Review the macOS requirement."
for object in "$app/Contents/MacOS/Flow" "$app/Contents/Helpers/ContactSource"; do
    [[ "$(xcrun lipo -archs "$object")" == arm64 ]] || block "Expected an arm64 app and helper."
done

check_app() {
    if [[ "$mode" == --package ]]; then
        "$root/Scripts/prepare-release.sh" --verify "$1"
        xcrun stapler validate "$1" || block "Stapled ticket required."
    else
        codesign --verify --deep --strict --all-architectures "$1"
    fi
}
# Check first so failed signing cannot leave a cask in the output directory.
check_app "$app"
mkdir -p "$root/.build/homebrew"
scratch="$(mktemp -d "$root/.build/homebrew/.work.XXXXXX")"
trap 'rm -r "$scratch" </dev/null' EXIT
mkdir -p "$scratch/output/Casks" "$scratch/unpacked"
asset="FLOW-$version-arm64.zip"
archive="$scratch/output/$asset"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
ditto -x -k "$archive" "$scratch/unpacked"
copy="$scratch/unpacked/FLOW.app"
check_app "$copy"
diff -qr "$app" "$copy" || block "Archive round trip changed the app."
cmp "$plist" "$copy/Contents/Info.plist" || block "Archive metadata changed."

cd "$scratch/output"
shasum -a 256 "$asset" > "$asset.sha256"
sha="$(cut -d ' ' -f 1 "$asset.sha256")"
[[ $sha =~ ^[0-9a-f]{64}$ ]] || block "Missing SHA-256 digest."
cask=Casks/flow-macos.rb
sed -e "s/@VERSION@/$version/g" -e "s/@BUNDLE_ID@/$bundle/g" -e "s/@SHA256@/$sha/g" \
    "$root/Packaging/Homebrew/flow-macos.rb.in" > "$cask"
/usr/bin/ruby --disable-gems -c "$cask"
shasum -a 256 -c "$asset.sha256"
/usr/bin/ruby --disable-gems "$root/Packaging/Homebrew/check-draft.rb" "$cask" "$asset" "$sha" "$bundle"
if [[ "$mode" == --dry-run ]]; then
    # Cross-check the same generated draft with the installed Homebrew Ruby if present.
    portable=/opt/homebrew/Library/Homebrew/vendor/portable-ruby/current/bin/ruby
    if [[ -x "$portable" ]]; then
        "$portable" --disable-gems -c "$cask"
        "$portable" --disable-gems "$root/Packaging/Homebrew/check-draft.rb" "$cask" "$asset" "$sha" "$bundle"
    fi
    if [[ -x /opt/homebrew/bin/brew ]]; then
        # Scope developer mode to this command so brew does not persist it.
        HOMEBREW_DEVELOPER=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 \
        HOMEBREW_NO_INSTALL_FROM_API=1 /opt/homebrew/bin/brew ruby "$root/Packaging/Homebrew/check-loader.rb"
    else
        echo "SKIP Homebrew loader unavailable at /opt/homebrew/bin/brew"
    fi
    echo "Dry run complete. Temporary ZIP and draft will be discarded."
    exit 0
fi

# Do not overwrite or silently retag an existing release.
target="$root/.build/homebrew/v$version"
mkdir "$target" || block "Cannot reserve the version directory. Preserve existing release digests."
cd "$root"
mv "$scratch/output/"* "$target/"
echo "Ready for operator review at $target"
