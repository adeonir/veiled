#!/bin/bash
set -euo pipefail

cd -- "$(dirname -- "$0")/.."

fail() {
    echo "error: $*" >&2
    exit 1
}

[[ $# -eq 1 ]] || fail "usage: scripts/publish.sh <version>"
version=$1
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "expected a version such as 0.1.0"
tag="v$version"

[[ "$(git branch --show-current)" == main ]] || fail "switch to main before publishing"
[[ -z "$(git status --porcelain)" ]] || fail "the working tree has uncommitted changes"

repo=adeonir/veiled
gh auth status --hostname github.com >/dev/null
git fetch origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse FETCH_HEAD)" ]] || fail "main differs from origin/main"
if git show-ref --verify --quiet "refs/tags/$tag"; then
    fail "tag $tag already exists locally"
fi
remote_tag=$(git ls-remote --refs origin "refs/tags/$tag")
[[ -z "$remote_tag" ]] || fail "tag $tag already exists on origin"

build_number() {
    /usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$1/Contents/Info.plist"
}

previous=$(gh api "repos/$repo/releases?per_page=100" --jq \
    '[.[] | select((.draft or .prerelease) | not) | select(any(.assets[]; .name == "Veiled.zip")) | .tag_name][0] // empty')
build=1
if [[ -n "$previous" ]]; then
    previous_dir=$(mktemp -d -t veiled-previous)
    gh release download "$previous" --repo "$repo" --pattern Veiled.zip --dir "$previous_dir"
    ditto -x -k "$previous_dir/Veiled.zip" "$previous_dir"
    published_build=$(build_number "$previous_dir/Veiled.app")
    [[ "$published_build" =~ ^[0-9]+$ ]] || fail "expected an integer build number in $previous, got $published_build"
    build=$((10#$published_build + 1))
fi

version_files=(App/project.yml App/Veiled.xcodeproj/project.pbxproj)
restore_version_files() {
    git restore --source=HEAD --staged --worktree -- "${version_files[@]}"
}
trap restore_version_files EXIT

VERSION=$version BUILD=$build perl -pi -e '
    s/^(\s*MARKETING_VERSION: ")[^"]*"/$1$ENV{VERSION}"/;
    s/^(\s*CURRENT_PROJECT_VERSION: ")[^"]*"/$1$ENV{BUILD}"/;
    s/^(\s*MARKETING_VERSION = )[^;]*;/$1$ENV{VERSION};/;
    s/^(\s*CURRENT_PROJECT_VERSION = )[^;]*;/$1$ENV{BUILD};/;
' "${version_files[@]}"

log=$(mktemp -t veiled-release)
VEILED_DOWNLOAD_URL_PREFIX="https://github.com/$repo/releases/download/$tag/" \
    scripts/release.sh | tee "$log"
distribution=$(sed -n 's/^Distribution directory: //p' "$log" | tail -1)
[[ -n "$distribution" && -s "$distribution/Veiled.zip" && -s "$distribution/feed/appcast.xml" ]] ||
    fail "release did not produce a ZIP and appcast"

app="$distribution/Veiled.xcarchive/Products/Applications/Veiled.app"
new_version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
new_build=$(build_number "$app")
[[ "$new_version" == "$version" && "$new_build" == "$build" ]] ||
    fail "built version $new_version ($new_build), expected $version ($build)"
grep -Fq "MARKETING_VERSION: \"$version\"" App/project.yml || fail "App/project.yml does not hold version $version"
grep -Fq "CURRENT_PROJECT_VERSION: \"$build\"" App/project.yml || fail "App/project.yml does not hold build $build"

if ! git diff --quiet -- "${version_files[@]}"; then
    git commit -m "build: release $version" -- "${version_files[@]}"
fi
trap - EXIT
git push origin HEAD:main ||
    fail "could not push the release commit to origin/main; the commit exists only in the local main"

gh release create "$tag" "$distribution/Veiled.zip" "$distribution/feed/appcast.xml" \
    --repo "$repo" --target "$(git rev-parse HEAD)" --title "$tag" --generate-notes --latest
