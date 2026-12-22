#!/bin/bash
# Everything CI checks, runnable locally: the changelog is tidy, the README lists every feature, the code is
# formatted, it builds and the tests pass.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/changelog.py
scripts/readme.py
swift format lint --recursive --strict Sources Tests Package.swift
swift build
swift test
echo "✓ All checks pass"
