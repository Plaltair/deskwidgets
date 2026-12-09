#!/bin/bash
# Makes a release from your Mac: runs the tests, builds the disk image with release.sh and creates a
# DRAFT release on GitHub with it. Nothing is public until you press "Publish release" on the page.
#
#   Tools/publish.sh 0.1.0
#
# Needs the GitHub CLI (`brew install gh`, then `gh auth login`) and write access to the repository.
# Signing works as in release.sh: set SIGN_IDENTITY and NOTARY_* if you have them (see docs/releasing.md).
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "error: $*" >&2; exit 1; }

version=${1:-}
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]]; then
  echo "usage: Tools/publish.sh <version>   (for example 0.1.0 or 0.2.0-beta.1)" >&2
  exit 2
fi
tag="v$version"

# The checks come first, so you find out in seconds and not after a long build.
command -v gh >/dev/null || die "the GitHub CLI is missing: brew install gh"
gh auth status >/dev/null 2>&1 || die "not signed in to GitHub: gh auth login"
[ -z "$(git status --porcelain)" ] || die "there are uncommitted changes: commit or stash them first"
branch=$(git symbolic-ref --short HEAD) || die "check out a branch first"
git fetch --quiet origin "$branch" || die "cannot fetch '$branch' from origin: did you push it?"
commit=$(git rev-parse HEAD)
[ "$commit" = "$(git rev-parse FETCH_HEAD)" ] || die "'$branch' differs from GitHub: git push (or git pull) first"
if gh release view "$tag" >/dev/null 2>&1; then die "the release $tag already exists"; fi
if [ -n "$(git ls-remote --tags origin "refs/tags/$tag")" ]; then die "the tag $tag already exists"; fi

echo "==> Testing"
swift test

# remove disk images of this version left by earlier runs, so only the new one is uploaded
for suffix in "" -unsigned -not-notarized; do
  rm -f "dist/DeskWidgets-$version$suffix.dmg" "dist/DeskWidgets-$version$suffix.dmg.sha256"
done
BUILD_NUMBER=$(git rev-list --count HEAD) Tools/release.sh "$version"

files=()
for suffix in "" -unsigned -not-notarized; do
  dmg="dist/DeskWidgets-$version$suffix.dmg"
  if [ -f "$dmg" ]; then files+=("$dmg" "$dmg.sha256"); fi
done
[ ${#files[@]} -gt 0 ] || die "release.sh did not produce a disk image"

echo "==> Creating the draft release $tag"
options=(--draft --target "$commit" --title "DeskWidgets $version")
# The release notes are this version's section of CHANGELOG.md; without one, GitHub writes them.
notes=$(awk -v start="## [$version]" '
  index($0, "## [") == 1 { printing = (index($0, start) == 1); next }
  printing { print }
' CHANGELOG.md 2>/dev/null || true)
if [ -n "${notes//[[:space:]]/}" ]; then
  options+=(--notes "$notes")
else
  echo "note: CHANGELOG.md has no section for $version, GitHub will write the notes"
  options+=(--generate-notes)
fi
if [[ $version == *-* ]]; then options+=(--prerelease); fi
gh release create "$tag" "${files[@]}" "${options[@]}"

echo
echo "The draft is ready. Open the link above, try the download, then press \"Publish release\"."
