#!/usr/bin/env python3
"""Checks the words users see against **Copy** in AGENTS.md: no cute or filler phrases, and card details that fit on one
line. It only catches the obvious ones; the rule is what to write by."""
import json
import re
import sys
from html import unescape

sys.dont_write_bytecode = True
from panel import ROOT, SOURCES

# What a narrow card fits, with room to spare.
LONGEST = 24
PHRASES = [
    "how you look", "make it yours", "your way", "said no", "hang on", "hold on", "hang tight", "in a sec", "didn[’']t stick",
    "handy", "oops", "whoops", "uh[- ]oh", "yay", "woohoo", "voil[aà]", "magic(?:al(?:ly)?)?", "effortless(?:ly)?", "seamless(?:ly)?",
    "supercharged?", "delightful", "blazing(?:ly)?", "say goodbye", "level up", "game[- ]chang\\w+", "at your fingertips",
    "simply", "easily", "just works", "all[- ]in[- ]one",
]
CHEESE = re.compile(rf"\b(?:{'|'.join(PHRASES)})\b", re.I)


def strings(text):
    """What's between quotes in code, without its comments."""
    return re.findall(r'"((?:[^"\\\n]|\\.)*)"', re.sub(r"(?m)(?<!:)//.*$", "", text))


code = [file for file in SOURCES.rglob("*.swift") if file.name != "Icon.swift"]
code += [ROOT / "assets/readme/render.swift", *(ROOT / "apps/raycast/src").rglob("*.ts*")]
words = {file: strings(file.read_text()) for file in code}
words[ROOT / "README.md"] = [unescape(re.sub(r"<(?!img)[^>]*>", "", (ROOT / "README.md").read_text()))]
# Only what's next: released notes stay as they were.
words[ROOT / "CHANGELOG.md"] = re.split(r"(?m)^## ", (ROOT / "CHANGELOG.md").read_text())[1].splitlines()
words[ROOT / "apps/raycast/README.md"] = (ROOT / "apps/raycast/README.md").read_text().splitlines()
package = json.loads((ROOT / "apps/raycast/package.json").read_text())
words[ROOT / "apps/raycast/package.json"] = [package["description"], *(c["description"] for c in package["commands"])]
for name in ["Info.plist", "Console.sdef"]:
    file = ROOT / "apps/mac/Resources" / name
    words[file] = file.read_text().splitlines()

problems = []
for file, lines in words.items():
    for line in lines:
        if found := CHEESE.search(line):
            problems.append(f"{file.relative_to(ROOT)}: say what it does instead of “{found[0]}”: {line.strip()[:80]}")
for file in (SOURCES / "Utilities").rglob("*.swift"):
    for detail in re.findall(r'\bdetail: "([^"\\]+)"', file.read_text()):
        if len(detail) > LONGEST or detail.endswith((".", "!")):
            problems.append(f"{file.relative_to(ROOT)}: at most {LONGEST} characters and no full stop: {detail}")
if problems:
    sys.exit("voice: " + "\n".join(problems))
