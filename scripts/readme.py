#!/usr/bin/env python3
"""Checks that the README covers everything on the panel. Its pictures can't be read, so the words beside them, which
screen readers use, must name every card and reading. Fails on one that's missing, and on a picture that isn't there."""
import re
import sys
from html import unescape
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def features():
    """The title of every card and reading, from the code of every utility on the panel."""
    app = (ROOT / "Sources/Console/App/Console.swift").read_text()
    titles = []
    for utility in re.findall(r"(\w+)\(\)", re.search(r"utilities: \[any Utility\] = \[(.*?)\]", app, re.S)[1]):
        code = "\n".join(file.read_text() for file in (ROOT / "Sources/Utilities" / utility).rglob("*.swift"))
        found = re.findall(r'\b(?:[cC]ard|Meter|Tweak|Autohide)\((?:[^()"]*(?:"[^"]*",[^()"]*)?)title: "([^"]+)"', code)
        titles += found or sys.exit(f"readme: found no cards in {utility}. Does scripts/readme.py need updating?")
    return titles


readme = (ROOT / "README.md").read_text()
described = unescape(" ".join(re.findall(r'alt="([^"]*)"', readme)))
pictures = re.findall(r'(?:src|srcset)="([^"]+)"', readme)
if missing := [title for title in features() if not re.search(rf"(?<!\w){re.escape(title)}(?![\w+])", described)]:
    sys.exit(f"readme: say what's new in the README's alt text, and in its pictures if it belongs there: {', '.join(missing)}")
if gone := [path for path in pictures if not (ROOT / path).exists()]:
    sys.exit(f"readme: no such picture. Run assets/readme/make.sh: {', '.join(gone)}")
