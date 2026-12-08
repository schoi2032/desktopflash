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

swift build "${build_options[@]}"
binary_dir="$(swift build "${build_options[@]}" --show-bin-path)"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/DesktopFlash.icns "$app/Contents/Resources/DesktopFlash.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$binary_dir/DesktopFlash" "$app/Contents/MacOS/DesktopFlash"
signing_options=(--force --sign "${SIGNING_IDENTITY:--}" --entitlements Resources/DesktopFlash.entitlements)
if [[ -n "${SIGNING_IDENTITY:-}" && "$SIGNING_IDENTITY" != "-" ]]; then
    signing_options+=(--options runtime --timestamp)
fi
codesign "${signing_options[@]}" "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
