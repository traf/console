#!/usr/bin/env python3
"""Refetches every icon in Sources/ConsoleKit/Support/Icon.swift from VS Icons in the variant below.
Add an icon by adding its case (raw value = VS name), then run this."""
import pathlib, re, urllib.request

VARIANT = "round-filled-radius-3-stroke-1.5"
# The Console logo is the settings gear in its rounded artwork, whatever the interface variant. Raw values
# must be unique, so its case is "logo" and the VS name lives here.
PINNED = {"logo": ("settings-gear1", "round-filled-radius-3-stroke-1.5")}
file = pathlib.Path(__file__).resolve().parent.parent / "Sources/ConsoleKit/Support/Icon.swift"
source = file.read_text()
cases = re.findall(r'^    case (\w+) = "([\w-]+)"$', source, re.M)

def artwork(case, name):
    name, variant = PINNED.get(case, (name, VARIANT))
    url = f"https://visual.systems/api/modules/icon/central/{name}.svg?variant={variant}&size=24"
    svg = urllib.request.urlopen(url, timeout=10).read().decode().strip()
    # Template images take their color from the context, so the artwork is plain black.
    return svg.replace("currentColor", "black").replace(' color="black"', "").replace("<g>", "").replace("</g>", "")

# Laid out the way swift-format leaves it, so regenerating keeps `scripts/check.sh` clean.
body = "\n".join(f'        case .{case}:\n            #"{artwork(case, name)}"#' for case, name in cases)
source = re.sub(r"(    private var svg: String \{\n        switch self \{\n).*?(\n        \}\n    \})",
                lambda m: m.group(1) + body + m.group(2), source, flags=re.S)
source = re.sub(r"variant `[\w.-]+`", f"variant `{VARIANT}`", source)
file.write_text(source)
print(f"{len(cases)} icons, {VARIANT}")
