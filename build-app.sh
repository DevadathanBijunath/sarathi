#!/bin/bash
# Builds SARATHI.app from app/*.swift.   bash build-app.sh [output folder]
# Needs Apple's Command Line Tools (xcode-select --install).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; out="${1:-$HOME/Applications}"
app="$out/SARATHI.app"; work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# The compiler can be older than the newest SDK, so prefer the SDK of the same major version.
sdk=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.*.sdk 2>/dev/null | tail -n 1 || true)
[ -n "$sdk" ] || sdk=$(xcrun --show-sdk-path)
b="$work/SARATHI.app/Contents"; mkdir -p "$b/MacOS" "$b/Resources" "$out"; cp "$here/app/examples.txt" "$here"/wake/*.onnx "$b/Resources/"
clang -O2 -c -isysroot "$sdk" -target "$(uname -m)-apple-macos26.0" "$here/app/voice.c" -o "$work/voice.o"
swiftc -O -wmo -swift-version 5 -import-objc-header "$here/app/voice.h" -sdk "$sdk" -target "$(uname -m)-apple-macos26.0" "$here"/app/*.swift "$work/voice.o" -o "$b/MacOS/SARATHI"
cat > "$b/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.sarathi</string>
<key>CFBundleName</key><string>SARATHI</string>
<key>CFBundleExecutable</key><string>SARATHI</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>2.3.1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Connects to your phone and laptop on your home network.</string>
<key>NSCameraUsageDescription</key><string>Takes one photo when you ask what’s in front of the camera. It stays on this Mac and isn’t saved.</string>
<key>NSMicrophoneUsageDescription</key><string>Listens for “Sarathi”, only when you turn that on. No sound is saved or sent.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Turns what you say into words, on this Mac.</string>
<key>NSAppleEventsUsageDescription</key><string>Shows notices and file pickers.</string>
</dict></plist>
PLIST
codesign --force --sign - "$work/SARATHI.app" 2>/dev/null
rm -rf "$app"; mv "$work/SARATHI.app" "$app"
echo "Built $app"
