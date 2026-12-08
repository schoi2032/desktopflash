#!/bin/bash
set -euo pipefail

if [[ "$#" -ne 3 || -z "${SPARKLE_SIGNING_KEY:-}" ]]; then
    printf '%s\n' 'Usage: sign-appcast.sh <archive> <release-tag> <output.xml> (requires SPARKLE_SIGNING_KEY)' >&2
    exit 1
fi
archive="$1"
tag="$2"
output="$3"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ || "$(basename "$archive")" != DesktopFlash-macOS.zip || "$output" != *.xml ]]; then
    printf '%s\n' 'Expected a stable vX.Y.Z tag, DesktopFlash-macOS.zip, and an XML output path.' >&2
    exit 1
fi

cd "$(dirname "$0")/.."
sparkle="$(Scripts/prepare-sparkle.sh)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
ditto -x -k "$archive" "$scratch"
plist="$scratch/DesktopFlash.app/Contents/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
build="$(plutil -extract CFBundleVersion raw "$plist")"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$plist")"
public_key="$(plutil -extract SUPublicEDKey raw "$plist")"
if [[ "v$version" != "$tag" || ! "$build" =~ ^[0-9]+$ || ! "$minimum" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ||
      "$public_key" != "$(cat Resources/UpdatePublicKey.txt)" ]]; then
    printf '%s\n' 'The built app has unexpected release metadata or an unexpected update verification key.' >&2
    exit 1
fi

signature="$(printf '%s\n' "$SPARKLE_SIGNING_KEY" | "$sparkle/bin/sign_update" --ed-key-file - -p "$archive")"
swift Scripts/VerifyUpdateSignature.swift "$archive" "$public_key" "$signature"
length="$(stat -f %z "$archive")"
repo=https://github.com/schoi2032/desktopflash
cat > "$output" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>DesktopFlash Updates</title>
        <link>$repo/releases</link>
        <item>
            <title>DesktopFlash $version</title>
            <link>$repo/releases/tag/$tag</link>
            <sparkle:version>$build</sparkle:version>
            <sparkle:shortVersionString>$version</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
            <enclosure url="$repo/releases/download/$tag/DesktopFlash-macOS.zip"
                length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
        </item>
    </channel>
</rss>
XML
printf '%s\n' "$SPARKLE_SIGNING_KEY" | "$sparkle/bin/sign_update" --ed-key-file - "$output"
printf '%s\n' "$SPARKLE_SIGNING_KEY" | "$sparkle/bin/sign_update" --ed-key-file - --verify "$output"
