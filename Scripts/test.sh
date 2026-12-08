#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p .build/module-cache
swiftc -module-cache-path "$PWD/.build/module-cache" -swift-version 5 \
    Sources/DesktopFlash/Organizer.swift Sources/DesktopFlash/Journal.swift \
    Tests/DesktopFlashTests/OrganizerTests.swift -o "$scratch/OrganizerTests"
"$scratch/OrganizerTests"
