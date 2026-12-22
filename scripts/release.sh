#!/bin/bash
# Ships what's under "Unreleased" in CHANGELOG.md. Installed copies update themselves.
#
#   scripts/release.sh              the changelog picks the version: Added or Removed is minor, the rest a patch
#   scripts/release.sh 2.0.0        pick it yourself
#   scripts/release.sh --dry-run    show the version and notes, change nothing
#
# One-time setup: a "Developer ID Application" certificate in the login keychain, the GitHub CLI signed in, an
# App Store Connect API key at ~/.appstoreconnect/private_keys/AuthKey_<id>.p8, and .env.release (gitignored)
# with ASC_KEY_ID, ASC_ISSUER_ID and DEV_ID_APP ("Developer ID Application: Name (TEAMID)").
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "✗ $1" >&2; exit 1; }
plist=Resources/Info.plist

# --- Version -------------------------------------------------------------------------------------------------
notes=$(scripts/changelog.py notes)
version=$(scripts/changelog.py next)
case "${1:-}" in
  ""|--dry-run) ;;
  *) [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Usage: scripts/release.sh [<version> | --dry-run]"; version="$1" ;;
esac
echo "→ Console $version"
echo "$notes"
if [ "${1:-}" = --dry-run ]; then exit; fi

# --- Preflight -----------------------------------------------------------------------------------------------
[ -z "$(git status --porcelain)" ] || fail "Commit or stash your changes first"
[ "$(git branch --show-current)" = main ] || fail "Switch to main first"
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && fail "v$version already exists"
[ -f .env.release ] || fail "Missing .env.release (see the top of this script)"
set -a; . ./.env.release; set +a
: "${ASC_KEY_ID:?set ASC_KEY_ID in .env.release}" "${ASC_ISSUER_ID:?set ASC_ISSUER_ID in .env.release}"
: "${DEV_ID_APP:?set DEV_ID_APP in .env.release}"
key="$HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8"
[ -f "$key" ] || fail "Missing $key"
gh auth status >/dev/null 2>&1 || fail "Sign in to the GitHub CLI: gh auth login"
scripts/check.sh

# Until it's committed, a failure puts both files back, so the same command can simply be run again.
trap 'git checkout -q HEAD -- "$plist" CHANGELOG.md' EXIT
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion $version" "$plist"
scripts/changelog.py ship "$version"

# --- Build, notarize, package --------------------------------------------------------------------------------
rm -rf dist && mkdir dist
scripts/bundle.sh "$DEV_ID_APP" dist
# Nothing about whoever built it goes out: no home folder, no email.
private=(-e "/Users/")
email=$(git config --global user.email || true)
[ -z "$email" ] || private+=(-e "$email")
leaks=$(LC_ALL=C grep -rlaF "${private[@]}" dist/Console.app || true)
[ -z "$leaks" ] || fail "Personal details in the built app: $leaks"
echo "→ Notarizing (a few minutes)…"
/usr/bin/ditto -c -k --keepParent dist/Console.app dist/Console.zip
xcrun notarytool submit dist/Console.zip --key "$key" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
xcrun stapler staple dist/Console.app
# Re-zip so the download carries the stapled ticket and opens offline without a Gatekeeper prompt.
rm dist/Console.zip && /usr/bin/ditto -c -k --keepParent dist/Console.app dist/Console.zip

# --- Publish -------------------------------------------------------------------------------------------------
git add "$plist" CHANGELOG.md
git commit -q -m "Release $version"
trap - EXIT
git tag "v$version"
publish=(gh release create "v$version" dist/Console.zip --title "Console $version" --notes "$notes" --latest)
git push -q origin HEAD "v$version" && "${publish[@]}" || fail "Built and committed, but not published. Finish with:
  git push origin HEAD v$version
  $(printf '%q ' "${publish[@]}")"
echo "✓ Console $version is out"
