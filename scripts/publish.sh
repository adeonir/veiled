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
app_version=$(sed -n 's/^[[:space:]]*MARKETING_VERSION: "\([^"]*\)"$/\1/p' App/project.yml)
[[ "$version" == "$app_version" ]] || fail "app version is $app_version, expected $version"

repo=adeonir/veiled
gh auth status --hostname github.com >/dev/null
git fetch origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse FETCH_HEAD)" ]] || fail "main differs from origin/main"
if git show-ref --verify --quiet "refs/tags/$tag"; then
    fail "tag $tag already exists locally"
fi
remote_tag=$(git ls-remote --refs origin "refs/tags/$tag")
[[ -z "$remote_tag" ]] || fail "tag $tag already exists on origin"

log=$(mktemp -t veiled-release)
VEILED_DOWNLOAD_URL_PREFIX="https://github.com/$repo/releases/download/$tag/" \
    scripts/release.sh | tee "$log"
distribution=$(sed -n 's/^Distribution directory: //p' "$log" | tail -1)
[[ -n "$distribution" && -s "$distribution/Veiled.zip" && -s "$distribution/feed/appcast.xml" ]] ||
    fail "release did not produce a ZIP and appcast"

gh release create "$tag" "$distribution/Veiled.zip" "$distribution/feed/appcast.xml" \
    --repo "$repo" --target "$(git rev-parse HEAD)" --title "$tag" --generate-notes --latest
