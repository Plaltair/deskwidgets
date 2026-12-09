#!/bin/bash
# Builds DeskWidgets.app (Apple silicon and Intel) and packs it into a disk image in dist/.
#
#   Tools/release.sh 0.1.0
#
# What you get depends on the credentials in the environment (see docs/releasing.md):
#   nothing                     DeskWidgets-0.1.0-unsigned.dmg       ad-hoc signed: macOS warns on first launch
#   SIGN_IDENTITY               DeskWidgets-0.1.0-not-notarized.dmg  signed with your Developer ID
#   SIGN_IDENTITY + NOTARY_*    DeskWidgets-0.1.0.dmg                signed, notarized and stapled: opens normally
#
# SIGN_IDENTITY   e.g. "Developer ID Application: Your Name (TEAMID)"
# NOTARY_APPLE_ID, NOTARY_TEAM_ID, NOTARY_PASSWORD (an app-specific password)
# BUILD_NUMBER    optional, defaults to 1
set -euo pipefail
cd "$(dirname "$0")/.."

version=${1:-}
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]]; then
  echo "usage: Tools/release.sh <version>   (for example 0.1.0 or 0.2.0-beta.1)" >&2
  exit 2
fi

identity=${SIGN_IDENTITY:-}
notarize=false
if [ -n "$identity" ] && [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_TEAM_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
  notarize=true
fi
if $notarize; then suffix=""; elif [ -n "$identity" ]; then suffix="-not-notarized"; else suffix="-unsigned"; fi

derived=.build/release-app
echo "==> Building DeskWidgets $version"
xcodebuild -project deskwidgets.xcodeproj -scheme DeskWidgetsApp -configuration Release \
  -derivedDataPath "$derived" -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="${version%%-*}" CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}" \
  CODE_SIGNING_ALLOWED=NO -quiet build

stage=$(mktemp -d)
trap 'rm -rf "${stage:?}"' EXIT
app="$stage/DeskWidgets.app"
ditto "$derived/Build/Products/Release/DeskWidgets.app" "$app"

echo "==> Signing (${identity:-ad-hoc})"
sign_options=(--force --options runtime --entitlements packaging/DeskWidgets.entitlements)
if [ -n "$identity" ]; then
  codesign "${sign_options[@]}" --timestamp --sign "$identity" "$app"
else
  codesign "${sign_options[@]}" --sign - "$app"
fi
codesign --verify --deep --strict "$app"

echo "==> Making the disk image"
mkdir -p dist
dmg="dist/DeskWidgets-$version$suffix.dmg"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "DeskWidgets" -srcfolder "$stage" -ov -format UDZO -quiet "$dmg"
if [ -n "$identity" ]; then
  codesign --force --timestamp --sign "$identity" "$dmg"
fi

if $notarize; then
  echo "==> Notarizing (this takes a few minutes)"
  result="$stage/notary.json"
  xcrun notarytool submit "$dmg" --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" \
    --password "$NOTARY_PASSWORD" --wait --output-format json > "$result"
  status=$(plutil -extract status raw -o - "$result")
  if [ "$status" != "Accepted" ]; then
    echo "Notarization failed: $status" >&2
    xcrun notarytool log "$(plutil -extract id raw -o - "$result")" --apple-id "$NOTARY_APPLE_ID" \
      --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD" >&2 || true
    exit 1
  fi
  xcrun stapler staple "$dmg"
fi

(cd dist && shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256")
echo "==> Done: $dmg"
