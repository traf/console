#!/bin/bash
# Gives the phone's web app what it shares with the Mac app: the design tokens, icons and app icon.
# Run it after changing `Theme` or an icon the phone uses. A test fails until then.
set -euo pipefail
cd "$(dirname "$0")/.."
WRITE_PHONE_THEME=1 swift test --package-path apps/mac --filter PhoneThemeTests
swift scripts/phone.swift
