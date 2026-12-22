#!/bin/bash
# Run Homebrew in an isolated copy. Nothing is installed into the user's prefix.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
cd "$(dirname "$0")/.."
head=$(git rev-parse --verify HEAD)
revisions=("$head")
if [[ $# == 1 && $1 =~ ^[a-f0-9]{7,40}$ ]]; then
    base=$(git rev-parse --verify "$1^{commit}")
    git merge-base --is-ancestor "$base" "$head"
    test "$base" != "$head"
    revisions=("$base" "$head")
elif [[ $# != 0 ]]; then
    echo "Usage: $0 [trusted previous source release commit]" >&2
    exit 2
fi
test -d /opt/homebrew/.git
# Homebrew protects its executable during formula builds. Keep the temporary
# copy outside /tmp, which the build sandbox grants write access to.
work=$(mktemp -d "$HOME/.flow-tap.XXXXXX")
[[ $work != *" "* ]] || { rmdir "$work"; echo "Homebrew requires a prefix without spaces." >&2; exit 1; }
trap 'rm -rf "$work"' EXIT
prefix="$work/brew"
export HOME="$work/home" XDG_CONFIG_HOME="$work/home/config" GIT_CONFIG_NOSYSTEM=1
export GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0
mkdir -p "$HOME" "$work/tmp" "$work/logs" "$work/cache" "$XDG_CONFIG_HOME"
git clone --shared --quiet --no-checkout . "$work/project"
git clone --shared --quiet /opt/homebrew "$prefix"
# Reuse the local Homebrew test dependencies when available.
if [[ -d /opt/homebrew/Library/Homebrew/vendor/bundle ]]; then
    ditto /opt/homebrew/Library/Homebrew/vendor/bundle "$prefix/Library/Homebrew/vendor/bundle"
fi
vendor=Library/Homebrew/vendor/portable-ruby
ruby_version=$(readlink "/opt/homebrew/$vendor/current")
[[ $ruby_version =~ ^[0-9._]+$ ]]
mkdir -p "$prefix/$vendor"
ditto "/opt/homebrew/$vendor/$ruby_version" "$prefix/$vendor/$ruby_version"
ln -s "$ruby_version" "$prefix/$vendor/current"
cd "$work"
run_brew() {
    env -i HOME="$HOME" USER="$(id -un)" PATH="$prefix/bin:$PATH" XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
        GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 \
        HOMEBREW_DEVELOPER=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_GITHUB_API=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 \
        HOMEBREW_NO_INSTALL_FROM_API=1 HOMEBREW_NO_INSTALL_CLEANUP=1 \
        HOMEBREW_CACHE="$work/cache" HOMEBREW_LOGS="$work/logs" HOMEBREW_TEMP="$work/tmp" \
        "$prefix/bin/brew" "$@"
}
test "$(run_brew --prefix)" = "$prefix"
test "$(run_brew --cellar)" = "$prefix/Cellar"
test "$(run_brew --repository)" = "$prefix"
echo "PASS temporary Homebrew prefix, repository and Cellar"
# This formula requires only Apple's developer tools. Keep the core tap empty.
core="$prefix/Library/Taps/homebrew/homebrew-core"
tap="$prefix/Library/Taps/flowtrial/homebrew-flow"
for location in "$core" "$tap"; do
    git init -q "$location"
    git -C "$location" -c user.name=Trial -c user.email=trial@example.invalid commit -qm "Local test" --allow-empty
done
name=flowtrial/flow/flow-macos-source
mkdir -p "$tap/Formula"
if [[ -f "$prefix/Library/Homebrew/cmd/trust.rb" ]]; then
    run_brew trust --formula "$name"
fi
fixture="$HOME/Library/Application Support/local.flow.studio"
mkdir -p "$fixture"
printf '%s\n' 'test settings' > "$fixture/settings.json"
check_settings() { test "$(cat "$fixture/settings.json")" = 'test settings'; }
for revision in "${revisions[@]}"; do
    git -C project checkout --detach --quiet "$revision"
    output=$(project/Scripts/prepare-source-release.sh --draft)
    archive=("$output"/*.tar.gz)
    test "$(cat "$output/REVISION")" = "$revision"
    version=$(plutil -extract CFBundleShortVersionString raw project/Resources/Info.plist)
    # Only the archive location changes. Keep the generated SHA and build logic.
    sed "s|^  url .*|  url \"file://$archive\"|" "$output/Formula/flow-macos-source.rb" \
        >"$tap/Formula/flow-macos-source.rb"
    git -C "$tap" add Formula
    git -C "$tap" -c user.name=Trial -c user.email=trial@example.invalid commit -qm "Fixture $version"
    if [[ $revision == "${revisions[0]}" ]]; then
        run_brew install --build-from-source "$name"
    else
        run_brew upgrade --build-from-source "$name"
    fi
    test "$("$prefix/bin/flow-macos" --version)" = "$version"
    run_brew test "$name"
    check_settings
    echo "PASS installed and verified $version with intact test settings"
done
run_brew uninstall --force "$name"
test ! -e "$prefix/bin/flow-macos"
test ! -L "$prefix/bin/flow-macos"
test ! -e "$prefix/Cellar/flow-macos-source"
check_settings
echo "PASS uninstalled test builds and kept test settings"
