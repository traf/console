#!/bin/bash
# Everything CI checks, runnable locally: the changelog is tidy, the README lists every feature, Raycast offers
# every card, the app sticks to its design system and voice, the code is formatted, it builds and the tests pass.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/changelog.py
scripts/readme.py
scripts/raycast.py --check
scripts/design.py
scripts/voice.py
swift format lint --recursive --strict apps/mac/Sources apps/mac/Tests apps/mac/Package.swift
swift build --package-path apps/mac
swift test --package-path apps/mac
echo "✓ All checks pass"
