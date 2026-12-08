#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
configuration="${CONFIGURATION:-release}"
output="${OUTPUT_DIRECTORY:-$PWD/dist}"
app="$output/DesktopFlash.app"
build_options=(-c "$configuration")
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
    build_options+=(--arch arm64 --arch x86_64)
fi
if [[ "${DESKTOPFLASH_SWIFTPM_DISABLE_SANDBOX:-0}" == 1 ]]; then
    build_options+=(--disable-sandbox)
fi

sparkle="$(Scripts/prepare-sparkle.sh)"
build_options+=(
    -Xswiftc "-F$sparkle"
    -Xlinker -rpath -Xlinker "@executable_path/../Frameworks"
)
swift build "${build_options[@]}"
binary_dir="$(swift build "${build_options[@]}" --show-bin-path)"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
framework="$app/Contents/Frameworks/Sparkle.framework"
ditto "$sparkle/Sparkle.framework" "$framework"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
cp Resources/DesktopFlash.icns "$app/Contents/Resources/DesktopFlash.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ -s Resources/UpdatePublicKey.txt ]]; then
    plutil -insert SUPublicEDKey -string "$(cat Resources/UpdatePublicKey.txt)" "$app/Contents/Info.plist"
fi
install -m 755 "$binary_dir/DesktopFlash" "$app/Contents/MacOS/DesktopFlash"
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
