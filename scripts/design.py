#!/usr/bin/env python3
"""Checks that the app sticks to its design system: every value comes from `Theme`, and every control is the shared one.
Fails with where it doesn't, and on tokens and icons nothing uses."""
import re
import sys

sys.dont_write_bytecode = True
from panel import ROOT, SOURCES

APP = SOURCES / "Console"
THEME = APP / "Interface/Style/Theme.swift"
ICONS = SOURCES / "ConsoleKit/Support/Icon.swift"
NUMBER = r"-?(?!(?:0|1)\b(?!\.))\d+(?:\.\d+)?\b"
SIZED = "padding|frame|square|opacity|offset|blur|scaleEffect|shadow|inset|insetBy|cornerRadius|rotationEffect|tracking"

# What to look for in the app's views, where it's fine, and what to do instead.
RULES = [
    (rf"\.(?:{SIZED})\([^)\n]*?(?<![\w.]){NUMBER}", [], "use a Theme token instead of a number"),
    (rf"\b(?:spacing|lineWidth|minLength|cornerRadius|duration): {NUMBER}", [], "use a Theme token instead of a number"),
    (r"\bColor\.(?!clear\b)[a-z]\w*|\bColor\((?!nsColor)|\bNSColor\((?!name)|(?<=[(\[ ])\.(?:white|black|gray|red|orange|yellow|green|blue|purple|pink)\b(?!:)",
     ["ToggleColor.swift", "ToggleColorRow.swift"], "use a color from Theme.Palette"),
    (r"\bFont\.|\.font\(\.|\.fontWeight\(|\.weight\(|\.bold\(\)", [], "use Theme.Typeface"),
    (r"\.(?:easeIn|easeOut|easeInOut|linear|smooth|snappy|bouncy|spring|interactiveSpring)\b(?=[,()])", [], "use Theme.Motion"),
    (r"\b(?:RoundedRectangle|UnevenRoundedRectangle)\(|\.\w+Material\b|\.material = \.", [], "use Theme.Shape or Theme.Palette"),
    (r"\bPicker\(", ["DropdownRow.swift"], "use DropdownRow"),
    (r"(?<!NS)\bMenu\(|\.pickerStyle\(|\.menuStyle\(|\bNSPopUpButton\b", [], "use DropdownRow"),
    (r"\.toggleStyle\(", ["CardSwitch.swift"], "use CardSwitch, or miniSwitch()"),
    (r"\.popover\(|\.help\(", [], "use InfoMark"),
    (r"Press\(\.row\)", ["RowButton.swift"], "use RowButton"),
    (r"\bSectionHeading\(", ["PanelSection.swift"], "use PanelSection"),
    (r"\.glassEffect\(", ["Header.swift", "IconButton.swift"], "use glass(_:in:)"),
    (r"Image\(systemName:", [], "use Icon"),
    (r"\.frame\(width: ([\w.]+), height: \1\)", [], "use square(_:)"),
]
# The same for all the code.
SHARED = [(r"\b(?:dlopen|dlsym)\(", ["PrivateCall.swift"], "use PrivateCall")]


def code(file):
    """The file without its comments, line by line."""
    return [re.sub(r"(?<!:)//.*", "", line) for line in file.read_text().splitlines()]


problems = []
for folder, rules in [(APP, RULES), (SOURCES, SHARED)]:
    for file in sorted(folder.rglob("*.swift")):
        if file in (THEME, ICONS):
            continue
        for number, line in enumerate(code(file), 1):
            for pattern, allowed, instead in rules:
                if file.name not in allowed and re.search(pattern, line):
                    problems.append(f"{file.relative_to(ROOT)}:{number}: {instead}\n    {line.strip()}")

drawings = [ROOT / "assets/readme/render.swift"]
everything = {file: "\n".join(code(file)) for file in [*SOURCES.rglob("*.swift"), *drawings]}
for file, pattern, kind in [(THEME, r"static (?:let|func) (\w+)", "token"), (ICONS, r"case (\w+) = ", "icon")]:
    own = everything[file]
    others = "\n".join(text for other, text in everything.items() if other != file)
    for name in re.findall(pattern, own):
        inside = len(re.findall(rf"\b{name}\b", own)) if kind == "token" else 0
        if not re.search(rf"\.{name}\b", others) and inside < 2:
            problems.append(f"{file.relative_to(ROOT)}: nothing uses the {kind} `{name}`. Remove it")

if problems:
    sys.exit("design: " + "\n".join(problems))
