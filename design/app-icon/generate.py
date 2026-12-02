#!/usr/bin/env python3
"""Writes the SweatBook app icon SVGs. Colors are the DESIGN.md tokens.

Render and install with:
  for v in default dark tinted; do
    rsvg-convert -w 1024 -h 1024 AppIcon-$v.svg | magick - -background black -alpha remove -alpha off \
      -strip ../../Sweatbook/Assets.xcassets/AppIcon.appiconset/AppIcon-$v.png
  done
"""
BG, ACCENT = "#120F0D", "#A8763E"
CANVAS = 1024
WIDTH, HEIGHT, STROKE, RADIUS = 432, 536, 40, 10   # the book
SPINE = 112                                         # spine rule, from the book's left edge
ENTRY = 160                                         # today's entry: the Strength square


def icon(background: str, mark: str) -> str:
    x, y = (CANVAS - WIDTH) / 2, (CANVAS - HEIGHT) / 2
    spine = x + SPINE
    entry_x = spine + (x + WIDTH - spine - ENTRY) / 2
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">'
        f'<rect width="{CANVAS}" height="{CANVAS}" fill="{background}"/>'
        f'<rect x="{x + STROKE / 2}" y="{y + STROKE / 2}" width="{WIDTH - STROKE}" height="{HEIGHT - STROKE}" '
        f'rx="{RADIUS}" fill="none" stroke="{mark}" stroke-width="{STROKE}"/>'
        f'<rect x="{spine - STROKE / 2}" y="{y}" width="{STROKE}" height="{HEIGHT}" fill="{mark}"/>'
        f'<rect x="{entry_x}" y="{(CANVAS - ENTRY) / 2}" width="{ENTRY}" height="{ENTRY}" rx="6" fill="{mark}"/>'
        "</svg>\n"
    )


VARIANTS = {
    "default": (BG, ACCENT),
    "dark": (BG, ACCENT),
    "tinted": ("#000000", "#FFFFFF"),  # grayscale; iOS applies the user's tint
}
for name, (background, mark) in VARIANTS.items():
    with open(f"AppIcon-{name}.svg", "w") as file:
        file.write(icon(background, mark))
