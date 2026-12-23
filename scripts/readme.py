#!/usr/bin/env python3
"""Checks that the README covers everything on the panel. Its pictures can't be read, so the words beside them, which
screen readers use, must name every card and reading. Fails on one that's missing, and on a picture that isn't there."""
import re
import sys
from html import unescape

sys.dont_write_bytecode = True
from panel import ROOT, titles

readme = (ROOT / "README.md").read_text()
described = unescape(" ".join(re.findall(r'alt="([^"]*)"', readme)))
pictures = re.findall(r'(?:src|srcset)="([^"]+)"', readme)
if missing := [title for title in titles() if not re.search(rf"(?<!\w){re.escape(title)}(?![\w+])", described)]:
    sys.exit(f"readme: say what's new in the README's alt text, and in its pictures if it belongs there: {', '.join(missing)}")
if gone := [path for path in pictures if not (ROOT / path).exists()]:
    sys.exit(f"readme: no such picture. Run assets/readme/make.sh: {', '.join(gone)}")
