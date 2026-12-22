#!/bin/bash
# Builds and signs Console.app into a directory. Used by build.sh (local) and release.sh (Developer ID).
# Usage: scripts/bundle.sh <signing identity, or - for ad hoc> <output directory>
set -euo pipefail
cd "$(dirname "$0")/.."
identity="${1:?signing identity}"
out="${2:?output directory}"

swift build -c release --arch arm64
bin=$(swift build -c release --arch arm64 --show-bin-path)
bundle=$out/Console.app
helper=$bundle/Contents/Library/Helpers/ConsoleStimHelper
rm -rf "$bundle"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Library/Helpers" "$bundle/Contents/Library/LaunchDaemons"
cp "$bin/Console" "$bundle/Contents/MacOS/Console"
cp Resources/Info.plist "$bundle/Contents/Info.plist"
# Geist ships with the app; ATSApplicationFontsPath registers it at launch.
mkdir -p "$bundle/Contents/Resources"
cp -R Resources/Fonts "$bundle/Contents/Resources/Fonts"
# The app icon, in every style macOS offers (light, dark, clear, tinted). actool prints a report even when it works.
report=$(xcrun actool Resources/Console.icon --compile "$bundle/Contents/Resources" --app-icon Console \
  --platform macosx --minimum-deployment-target 26.0 --output-partial-info-plist /dev/null --errors 2>&1) || { echo "$report" >&2; exit 1; }
[ -f "$bundle/Contents/Resources/Assets.car" ] || { echo "$report" >&2; exit 1; }
cp "$bin/ConsoleStimHelper" "$helper"
cp Sources/Utilities/Stim/Helper/systems.visual.console.stim.plist "$bundle/Contents/Library/LaunchDaemons/"

# Debug info names the folders of whoever built it, so it never ships.
strip -S "$bundle/Contents/MacOS/Console" "$helper"

# Stim+ needs the app and helper signed by one Apple team; ad-hoc builds only run Stim. Developer ID signatures
# carry a secure timestamp, which notarization requires.
timestamp=()
[[ "$identity" == *"Developer ID"* ]] && timestamp=(--timestamp)
codesign --force --sign "$identity" ${timestamp[@]+"${timestamp[@]}"} --identifier systems.visual.console.stim-helper --options runtime "$helper"
codesign --force --sign "$identity" ${timestamp[@]+"${timestamp[@]}"} --options runtime "$bundle"
codesign --verify --deep --strict "$bundle"
