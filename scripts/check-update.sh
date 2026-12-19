#!/bin/bash
# Verify a real signed appcast with Sparkle, without downloading or installing an update.
set -euo pipefail
cd "$(dirname "$0")/.."
source_app="$PWD/dist/Linden.app/Contents"
probe=$(mktemp -d)
trap 'rm -rf "$probe"' EXIT
bundle="$probe/Probe.app"
mkdir -p "$bundle/Contents/MacOS"
ditto "$source_app/Frameworks" "$bundle/Contents/Frameworks"
plist="$bundle/Contents/Info.plist"
cp "$source_app/Info.plist" "$plist"
version="$(plutil -extract CFBundleVersion raw "$plist")"
plutil -replace CFBundleVersion -string 0.3.0 "$plist"
plutil -replace CFBundleShortVersionString -string 0.3.0 "$plist"
plutil -replace CFBundleExecutable -string Probe "$plist"
if [[ -n "${1:-}" ]]; then
  plutil -replace SUFeedURL -string "$1" "$plist"
fi
swiftc -swift-version 6 -F "$bundle/Contents/Frameworks" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks scripts/check-update.swift -o "$bundle/Contents/MacOS/Probe"
codesign --force -s - "$bundle"
"$bundle/Contents/MacOS/Probe" "$version" -SUEnableAutomaticChecks NO -SUAutomaticallyUpdate NO
