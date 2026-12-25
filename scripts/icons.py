#!/usr/bin/env python3
"""Refetches every icon in the app's Icon.swift from VS Icons in the variants below, but for the few drawn here.
Add an icon by adding its case (raw value = VS name), then run this."""
import pathlib, re, urllib.request

VARIANT = "round-filled-radius-2-stroke-1.5"
# The same icons without any rounding, for the Mono theme.
SQUARE = "square-filled-radius-0-stroke-1.5"
# The Console logo is the settings gear in its rounded artwork, whatever the interface variant or theme. Raw values
# must be unique, so its case is "logo" and the VS name lives here.
PINNED = {"logo": ("settings-gear1", "round-filled-radius-3-stroke-1.5")}
# Drawn here instead: VS's bars-two, as wide as its square and with the lines closer together, for its small size.
DRAWN = {
    ("dragHandle", VARIANT): '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none"><path d="M0 8.25C0 7.83579 0.33579 7.5 0.75 7.5H23.25C23.6642 7.5 24 7.83579 24 8.25C24 8.66421 23.6642 9.0 23.25 9.0H0.75C0.33579 9.0 0 8.66421 0 8.25ZM0 15.75C0 15.33579 0.33579 15.0 0.75 15.0H23.25C23.6642 15.0 24 15.33579 24 15.75C24 16.16421 23.6642 16.5 23.25 16.5H0.75C0.33579 16.5 0 16.16421 0 15.75Z" fill="black"/></svg>',
    ("dragHandle", SQUARE): '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none"><path d="M0 7.5H24V9H0V7.5ZM0 15H24V16.5H0V15Z" fill="black"/></svg>',
}
folder = pathlib.Path(__file__).resolve().parent.parent / "apps/mac/Sources/ConsoleKit/Support"
cases = re.findall(r'^    case (\w+) = "([\w-]+)"$', (folder / "Icon.swift").read_text(), re.M)

def artwork(case, name, variant):
    if (case, variant) in DRAWN:
        return DRAWN[case, variant]
    name, variant = PINNED.get(case, (name, variant))
    url = f"https://visual.systems/api/modules/icon/central/{name}.svg?variant={variant}&size=24"
    svg = urllib.request.urlopen(url, timeout=10).read().decode().strip()
    # Template images take their color from the context, so the artwork is plain black.
    return svg.replace("currentColor", "black").replace(' color="black"', "").replace("<g>", "").replace("</g>", "")

def write(file, variant):
    # Laid out the way swift-format leaves it, so regenerating keeps `scripts/check.sh` clean.
    body = "\n".join(f'        case .{case}:\n            #"{artwork(case, name, variant)}"#' for case, name in cases)
    source = file.read_text()
    source = re.sub(r"(    (?:private )?var \w+: String \{\n        switch self \{\n).*?(\n        \}\n    \})",
                    lambda m: m.group(1) + body + m.group(2), source, flags=re.S)
    file.write_text(re.sub(r"variant `[\w.-]+`", f"variant `{variant}`", source))

write(folder / "Icon.swift", VARIANT)
write(folder / "SquareIcon.swift", SQUARE)
print(f"{len(cases)} icons, {VARIANT} and {SQUARE}")
