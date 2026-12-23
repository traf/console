#!/bin/bash
# Builds and signs Console.app into a directory. Used by build.sh (local) and release.sh (Developer ID).
# Usage: scripts/bundle.sh <signing identity, or - for ad hoc> <output directory>
set -euo pipefail
cd "$(dirname "$0")/.."
identity="${1:?signing identity}"
out="${2:?output directory}"
mac=apps/mac

swift build --package-path $mac -c release --arch arm64
bin=$(swift build --package-path $mac -c release --arch arm64 --show-bin-path)
bundle=$out/Console.app
helper=$bundle/Contents/Library/Helpers/ConsoleStimHelper
rm -rf "$bundle"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Library/Helpers" "$bundle/Contents/Library/LaunchDaemons"
cp "$bin/Console" "$bundle/Contents/MacOS/Console"
cp $mac/Resources/Info.plist "$bundle/Contents/Info.plist"
# Geist ships with the app; ATSApplicationFontsPath registers it at launch.
mkdir -p "$bundle/Contents/Resources"
cp -R $mac/Resources/Fonts "$bundle/Contents/Resources/Fonts"
# What AppleScript, and so Raycast, can ask Console to do.
cp $mac/Resources/Console.sdef "$bundle/Contents/Resources/"
# The app icon, in every style macOS offers (light, dark, clear, tinted), and the accent color. actool prints a report even when it works.
report=$(xcrun actool $mac/Resources/Console.icon $mac/Resources/Colors.xcassets --compile "$bundle/Contents/Resources" --app-icon Console --accent-color AccentColor \
  --platform macosx --minimum-deployment-target 26.0 --output-partial-info-plist /dev/null --errors 2>&1) || { echo "$report" >&2; exit 1; }
[ -f "$bundle/Contents/Resources/Assets.car" ] || { echo "$report" >&2; exit 1; }
cp "$bin/ConsoleStimHelper" "$helper"
cp $mac/Sources/Utilities/Stim/Helper/systems.visual.console.stim.plist "$bundle/Contents/Library/LaunchDaemons/"

# Debug info names the folders of whoever built it, so it never ships.
strip -S "$bundle/Contents/MacOS/Console" "$helper"

# Stim+ needs the app and helper signed by one Apple team; ad-hoc builds only run Stim. Developer ID signatures
# carry a secure timestamp, which notarization requires.
timestamp=()
[[ "$identity" == *"Developer ID"* ]] && timestamp=(--timestamp)
codesign --force --sign "$identity" ${timestamp[@]+"${timestamp[@]}"} --identifier systems.visual.console.stim-helper --options runtime "$helper"
# The camera needs saying so, or macOS turns it down without asking.
codesign --force --sign "$identity" ${timestamp[@]+"${timestamp[@]}"} --options runtime \
  --entitlements $mac/Resources/Console.entitlements "$bundle"
codesign --verify --deep --strict "$bundle"
