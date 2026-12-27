#!/bin/bash
# Makes the animated demo at the top of the README:  bash tools/demo.sh
set -euo pipefail
cd "$(dirname "$0")/.."; t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; [ -d "$sdk" ] || sdk=$(xcrun --show-sdk-path)
swiftc -parse-as-library -swift-version 5 -sdk "$sdk" -target arm64-apple-macosx26.0 tools/demo.swift app/Sprite.swift -o "$t/demo"
"$t/demo" "${1:-images/demo.gif}"
