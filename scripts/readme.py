#!/usr/bin/env python3
"""Keeps the README's feature cards matching the app. Reads every card and reading from the code, then adds, removes
and orders the README's cards to match, with the same icons. What a card says is kept, and is yours to write.

Fails when it changed something, or a card has no description yet, so nothing ships out of step."""
import re
import sys
from html import escape, unescape
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
README = ROOT / "README.md"
ICONS = ROOT / "docs/icons"
TODO = "TODO: say what it does"
COLUMNS = 4
LONGEST = 24  # characters, so every line fits its column
WIDTH = 300  # more than fits, so GitHub fills the page instead of shrinking the table to its text
GREY = "#848D97"  # readable on GitHub's light and dark pages


def features():
    """[(title, icon)] for everything on the panel, grouped by utility in panel order."""
    app = (ROOT / "Sources/Console/App/Console.swift").read_text()
    utilities = re.findall(r"(\w+)\(\)", re.search(r"utilities: \[any Utility\] = \[(.*?)\]", app, re.S)[1])
    groups = []
    for utility in utilities:
        group = []
        for file in sorted((ROOT / "Sources/Utilities" / utility).rglob("*.swift")):
            code = file.read_text()
            for before, title in re.findall(r'\b(?:[cC]ard|Meter|Tweak|Autohide)\(([^()"]*(?:"[^"]*",[^()"]*)?)title: "([^"]+)"', code):
                icon = re.search(r"\.(\w+),\s*$", before) if "glyph:" not in before else None
                icon = icon or re.search(r"\.icon\(\.(\w+)\)", code)
                group.append((title, icon[1] if icon else sys.exit(f"readme: no icon found for {title}")))
        groups.append(group or sys.exit(f"readme: found no cards in {utility}. Does scripts/readme.py need updating?"))
    return groups


def slug(title):
    return title.lower().replace("+", "-plus").replace(" ", "-")


def cell(title, text):
    return (
        f'<td width="{WIDTH}" valign="top" nowrap><br><img src="docs/icons/{slug(title)}.svg" width="24" height="24" alt="">'
        f"<br><br><b>{escape(title)}</b><br>{text}<br><br></td>\n"
    )


def sync():
    readme = README.read_text()
    table = re.search(r"<table>.*?</table>", readme, re.S) or sys.exit("readme: the feature table is missing")
    text = {unescape(title): line for title, line in re.findall(r"<b>(.*?)</b><br>(.*?)<br>", table[0])}
    known = list(text)
    order = lambda feature: known.index(feature[0]) if feature[0] in text else len(known)
    cards = [feature for group in features() for feature in sorted(group, key=order)]

    cells = [cell(title, text.get(title, TODO)) for title, _ in cards]
    # A body per row, or GitHub tints every second one.
    rows = "".join(
        f"<tbody>\n<tr>\n{''.join(cells[i:i + COLUMNS])}</tr>\n</tbody>\n" for i in range(0, len(cells), COLUMNS))
    files = {README: readme.replace(table[0], f"<table>\n{rows}</table>")}
    source = (ROOT / "Sources/ConsoleKit/Support/Icon.swift").read_text()
    for title, icon in cards:
        svg = re.search(rf'case \.{icon}:\s*#*"(<svg.*?</svg>)"', source, re.S)[1]
        files[ICONS / f"{slug(title)}.svg"] = re.sub(r'(fill|stroke)="(?!none)[^"]*"', rf'\1="{GREY}"', svg) + "\n"

    stale = [file for file in ICONS.glob("*.svg") if file not in files]
    changed = [file for file, new in files.items() if not file.exists() or file.read_text() != new]
    for file in stale:
        file.unlink()
    for file in changed:
        file.parent.mkdir(exist_ok=True)
        file.write_text(files[file])
    if TODO in files[README]:
        sys.exit("readme: new feature. Replace the TODO in README.md with one short line")
    if long := [title for title, line in text.items() if len(unescape(line)) > LONGEST]:
        sys.exit(f"readme: keep these to {LONGEST} characters, so every card is one line: {', '.join(long)}")
    if stale or changed:
        sys.exit("readme: updated to match the app. Look it over and run this again")


sync()
