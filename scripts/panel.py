"""What's on Console's panel, read from its code. For the checks that keep other lists the same as it."""
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "apps/mac/Sources"
CARDS = "[cC]ard|Tweak|Autohide"


def titles(kinds=f"{CARDS}|Meter"):
    """The title of every card and reading, or of only some `kinds`, from the code of every utility on the panel."""
    app = (SOURCES / "Console/App/Console.swift").read_text()
    titles = []
    for utility in re.findall(r"(\w+)\(\)", re.search(r"utilities: \[any Utility\] = \[(.*?)\]", app, re.S)[1]):
        code = "\n".join(file.read_text() for file in sorted((SOURCES / "Utilities" / utility).rglob("*.swift")))
        pattern = r'\b(?:%s)\((?:[^()"]*(?:"[^"]*",[^()"]*)?)title: "([^"]+)"'
        if not re.search(pattern % f"{CARDS}|Meter|Ranking", code):
            sys.exit(f"panel: found no cards or lists in {utility}. Does scripts/panel.py need updating?")
        titles += re.findall(pattern % kinds, code)
    return titles
