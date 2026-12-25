#!/bin/bash
# Packages Console and installs it in /Applications, where a downloaded copy goes, then opens it. So what runs is
# the real thing: System Settings' file picker, login items and permissions all see it as users will.
# Set CONSOLE_SIGNING_IDENTITY to pick a signing identity.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p apps/mac/.build
staging=$(mktemp -d apps/mac/.build/console-XXXXXX)
trap 'rm -rf "$staging"' EXIT

# Signed like a release when it can be: macOS ties permissions, such as the camera, to who signed the app, so going from
# one to the other would ask again. Stim+ needs the app and helper signed by one Apple team; ad-hoc builds only run Stim.
signer() { security find-identity -v -p codesigning | grep "\"$1" | head -1 | awk '{print $2}' || true; }
identity=${CONSOLE_SIGNING_IDENTITY:-$(signer "Developer ID Application")}
identity=${identity:-$(signer "Apple Development")}
identity=${identity:--}
scripts/bundle.sh "$identity" "$staging"
if [ "$identity" = - ]; then echo "Ad-hoc build: Stim works; Stim+ needs an Apple Development identity."; fi

# Quit normally so a running Stim+ session restores sleep first. Matched by path and bundle ID, never Apple's Console.
app="/Applications/Console.app"
copies=("$app/Contents/MacOS/Console" "$HOME/Applications/Console.app/Contents/MacOS/Console")
running() { for copy in "${copies[@]}"; do pgrep -qf "^$copy" && return 0; done; return 1; }
if running; then
  # "if … is running" keeps AppleScript from launching a copy just to quit it if it exits in between.
  osascript -e 'if application id "systems.visual.console" is running then tell application id "systems.visual.console" to quit'
  while running; do sleep 0.2; done
fi
# Replaces only a Console; anything else there stays.
if [ -e "$app" ] && [ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null)" != systems.visual.console ]; then
  echo "$app isn't Console; move it and build again." >&2
  exit 1
fi
rm -rf "$app"
mv "$staging/Console.app" "$app"
open "$app"
