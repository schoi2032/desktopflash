#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
configuration="${CONFIGURATION:-release}"
output="${OUTPUT_DIRECTORY:-$PWD/dist}"
app="$output/DesktopFlash.app"
sparkle="$(Scripts/prepare-sparkle.sh)"
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
    deployment_target="$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)"
    sdk="$(xcrun --show-sdk-path)"
    universal_build="$PWD/.build/universal/$configuration"
    mkdir -p "$universal_build"
    case "$configuration" in
        debug) compiler_options=(-Onone -g) ;;
        release) compiler_options=(-O -whole-module-optimization) ;;
        *) printf '%s\n' "Unknown configuration: $configuration" >&2; exit 1 ;;
    esac
    for architecture in arm64 x86_64; do
        swiftc -target "$architecture-apple-macosx$deployment_target" -sdk "$sdk" -swift-version 5 \
            "${compiler_options[@]}" -F "$sparkle" -Xlinker -rpath -Xlinker "@executable_path/../Frameworks" \
            Sources/DesktopFlash/*.swift -o "$universal_build/DesktopFlash-$architecture"
    done
    binary="$universal_build/DesktopFlash"
    lipo -create "$universal_build/DesktopFlash-arm64" "$universal_build/DesktopFlash-x86_64" -output "$binary"
    lipo "$binary" -verify_arch arm64 x86_64
else
    build_options=(-c "$configuration" -Xswiftc "-F$sparkle" -Xlinker -rpath -Xlinker "@executable_path/../Frameworks")
    if [[ "${DESKTOPFLASH_SWIFTPM_DISABLE_SANDBOX:-0}" == 1 ]]; then
        build_options+=(--disable-sandbox)
    fi
    swift build "${build_options[@]}"
    binary="$(swift build "${build_options[@]}" --show-bin-path)/DesktopFlash"
fi
if ! otool -L "$binary" | awk '/@rpath\/Sparkle.framework\// { linked = 1 } END { exit !linked }'; then
    printf '%s\n' 'The app is missing its Sparkle framework link.' >&2
    exit 1
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
framework="$app/Contents/Frameworks/Sparkle.framework"
ditto "$sparkle/Sparkle.framework" "$framework"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
cp Resources/DesktopFlash.icns "$app/Contents/Resources/DesktopFlash.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ -s Resources/UpdatePublicKey.txt ]]; then
    plutil -insert SUPublicEDKey -string "$(cat Resources/UpdatePublicKey.txt)" "$app/Contents/Info.plist"
fi
install -m 755 "$binary" "$app/Contents/MacOS/DesktopFlash"
signing_options=(--force --sign "${SIGNING_IDENTITY:--}" --entitlements Resources/DesktopFlash.entitlements)
if [[ -n "${SIGNING_IDENTITY:-}" && "$SIGNING_IDENTITY" != "-" ]]; then
    for component in Versions/B/XPCServices/Installer.xpc Versions/B/Autoupdate Versions/B/Updater.app; do
        codesign --force --sign "$SIGNING_IDENTITY" --options runtime --timestamp "$framework/$component"
    done
    codesign --force --sign "$SIGNING_IDENTITY" --options runtime --timestamp --preserve-metadata=entitlements \
        "$framework/Versions/B/XPCServices/Downloader.xpc"
    codesign --force --sign "$SIGNING_IDENTITY" --options runtime --timestamp "$framework"
    signing_options+=(--options runtime --timestamp)
fi
codesign "${signing_options[@]}" "$app"
codesign --verify --deep --strict "$app"
printf '%s\n' "$app"
