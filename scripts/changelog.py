#!/usr/bin/env python3
"""CHANGELOG.md decides each release. Every change is one short bullet under Unreleased, starting with Added,
Changed, Fixed or Removed.

  scripts/changelog.py            check the format
  scripts/changelog.py next       the version Unreleased becomes: Added or Removed is minor, anything else a patch
  scripts/changelog.py notes      what's in Unreleased, as release notes
  scripts/changelog.py ship 1.1.0 turn Unreleased into 1.1.0
"""
import pathlib, plistlib, re, sys

LONGEST = 90
root = pathlib.Path(__file__).resolve().parent.parent
file = root / "CHANGELOG.md"
text = file.read_text()
sections = re.findall(r"^## ([^\n]+)\n(.*?)(?=^## |\Z)", text, re.S | re.M)
if not sections or sections[0][0] != "Unreleased":
    sys.exit("CHANGELOG.md has to start with ## Unreleased.")

problems = []
for version, body in sections:
    for line in filter(None, map(str.strip, body.splitlines())):
        if not re.match(r"- (Added|Changed|Fixed|Removed) ", line):
            problems.append(f"Start with Added, Changed, Fixed or Removed: {line}")
        elif len(line) > LONGEST:
            problems.append(f"Keep it under {LONGEST} characters: {line}")
        elif line.endswith("."):
            problems.append(f"No full stop: {line}")
if problems:
    sys.exit("\n".join(problems))

command = sys.argv[1] if len(sys.argv) > 1 else "check"
notes = "\n".join(filter(None, map(str.strip, sections[0][1].splitlines())))
if command == "check":
    print("Changelog is tidy")
    sys.exit()
if not notes:
    sys.exit("Nothing under Unreleased in CHANGELOG.md to ship.")
if command == "notes":
    print(notes)
elif command == "next":
    current = plistlib.loads((root / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    major, minor, patch = map(int, current.split("."))
    if current not in (version for version, _ in sections):
        print(current)  # Not out yet: the first release.
    elif re.search(r"^- (Added|Removed) ", notes, re.M):
        print(f"{major}.{minor + 1}.0")
    else:
        print(f"{major}.{minor}.{patch + 1}")
elif command == "ship":
    file.write_text(text.replace("## Unreleased\n", f"## Unreleased\n\n## {sys.argv[2]}\n", 1))
else:
    sys.exit(__doc__)
