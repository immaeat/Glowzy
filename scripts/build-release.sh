#!/bin/bash
# Builds a universal build/Release/Glowzy-<version>.dmg.
#
#   scripts/build-release.sh              Signs ad hoc. macOS blocks the first launch on other Macs.
#   scripts/build-release.sh --notarize   Signs with a Developer ID and notarizes, for distribution.
#
# --notarize needs two variables:
#   SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)"
#   NOTARY_PROFILE  A keychain profile created once with `xcrun notarytool store-credentials`.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

mode="${1:---local}"
identity="-"
if [[ "$mode" == "--notarize" ]]; then
    : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to your Developer ID Application identity}"
    : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
    identity="$SIGN_IDENTITY"
elif [[ "$mode" != "--local" ]]; then
    echo "Usage: scripts/build-release.sh [--local|--notarize]" >&2
    exit 2
fi

output="build/Release"
mkdir -p "$output"
stage="$(mktemp -d)"
chmod 755 "$stage" # Becomes the root of the image, and mktemp makes it private.
trap 'rm -rf "$stage"' EXIT
app="$stage/Glowzy.app"

echo "Building…"
# The build is always signed ad hoc, and signed again below for distribution.
# Debug symbols are stripped because they contain the full paths of the source files, including the user name.
xcodebuild -project Glowzy.xcodeproj -scheme Glowzy -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData -quiet \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=debugging build
ditto build/DerivedData/Build/Products/Release/Glowzy.app "$app"

if [[ "$identity" != "-" ]]; then
    echo "Signing…"
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --strict "$app"

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
dmg="$output/Glowzy-$version.dmg"

echo "Packaging…"
ln -s /Applications "$stage/Applications"
hdiutil create -volname Glowzy -srcfolder "$stage" -format UDZO -ov -quiet "$dmg"

if [[ "$mode" == "--notarize" ]]; then
    codesign --sign "$identity" --timestamp "$dmg"
    echo "Notarizing…"
    if ! result="$(xcrun notarytool submit "$dmg" \
        --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)"; then
        printf '%s\n' "$result" >&2
        exit 1
    fi
    status="$(printf '%s\n' "$result" | plutil -extract status raw -)"
    if [[ "$status" != "Accepted" ]]; then
        submission_id="$(printf '%s\n' "$result" | plutil -extract id raw -)"
        xcrun notarytool log "$submission_id" --keychain-profile "$NOTARY_PROFILE" >&2
        exit 1
    fi
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$dmg"
fi

echo "Done: $PWD/$dmg"
