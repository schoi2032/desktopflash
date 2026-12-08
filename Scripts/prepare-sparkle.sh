#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
version=2.10.1
checksum=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
cache="$PWD/.build/sparkle"
directory="$cache/$version"
if [[ ! -f "$directory/.verified" ]]; then
    mkdir -p "$cache"
    work="$(mktemp -d "$cache/download.XXXXXXXX")"
    trap 'rm -rf "$work"' EXIT
    curl --fail --silent --show-error --location --retry 3 \
        --proto '=https' --proto-redir '=https' \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
        -o "$work/Sparkle.tar.xz"
    printf '%s  %s\n' "$checksum" "$work/Sparkle.tar.xz" | shasum -a 256 -c >&2
    mkdir -p "$directory"
    tar -xJf "$work/Sparkle.tar.xz" -C "$directory"
    touch "$directory/.verified"
fi
printf '%s\n' "$directory"
