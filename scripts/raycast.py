#!/usr/bin/env python3
"""Keeps the choices in Raycast's dropdown the same as the cards on Console's panel. Raycast needs them written down in
apps/raycast/package.json, so this updates that list. With --check it only fails when they differ."""
import json
import sys

sys.dont_write_bytecode = True
from panel import CARDS, ROOT, titles


def choice(title):
    """`Dock` for `Hide Dock`, since the command is already called Toggle. The value stays the card's own title."""
    name = title.removeprefix("Hide ")
    return {"title": name[0].upper() + name[1:], "value": title}


file = ROOT / "apps/raycast/package.json"
manifest = json.loads(file.read_text())
argument = manifest["commands"][0]["arguments"][0]
cards = titles(CARDS)
old = argument["data"]
# Kept in the order they're in, which can be changed by hand. New ones go last.
order = [each["value"] for each in old]
new = [choice(title) for title in sorted(cards, key=lambda it: order.index(it) if it in order else len(order))]
if new == old:
    sys.exit()
if "--check" in sys.argv:
    sys.exit("raycast: its dropdown doesn't match Console's cards. Run scripts/raycast.py")
argument["data"] = new
file.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
print("raycast: " + ", ".join(each["title"] for each in new))
