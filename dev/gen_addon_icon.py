#!/usr/bin/env python3
"""Draws the mod's icon for Multiverse's addon strip, and a sheet to choose from.

MV/data/mv_scripts/addon-icon.lua renders each addon's icon at 24x14 and wants
two images per addon: <name>_on.png resting and <name>_select2.png hovered. The
name comes from the event, so ADDON_NAMED_LOCATIONS asks for
img/addons/named_locations_on.png and named_locations_select2.png.

    python3 gen_addon_icon.py sheet     write a magnified sheet of candidates
    python3 gen_addon_icon.py <name>    write that candidate as the shipped icon

Candidates are drawn in the mod's own vocabulary rather than invented: the
frame's white line and blue glow, and the compass ribbon's three dot sizes in
their real colours. At 24x14 nothing subtler survives.

Needs Pillow (dev/venv has it).
"""
import os
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "NamedLocations" / "img" / "addons"
# Preview sheet; NL_OUT overrides the folder (default dev/out/).
SHEET = Path(os.environ.get("NL_OUT") or ROOT / "dev" / "out") / "named-locations-addon-icon.png"

W, H = 24, 14

# The mod's palette, from named_locations.lua and gen_frames.py.
LINE = (255, 255, 255, 255)
GLOW = (121, 168, 255, 110)
FILL = (23, 44, 62, 230)
DOT_UNVISITED = (255, 255, 255, 255)
DOT_VISITED = (115, 115, 115, 255)
DOT_EXIT = (217, 56, 56, 255)
# Hovered: MV swaps to a second image rather than tinting, so the difference has
# to be drawn. Brightening is what FTL's own buttons do -- and it must be only
# brightening: the dots' colours mean something (red is the sector exit, grey a
# beacon already visited), so recolouring one to signal hover would be the icon
# telling a small lie about the compass it stands for.
FILL_HOVER = (52, 84, 112, 240)
LINE_REST = (216, 222, 232, 255)   # hover takes it the rest of the way to white

# The ribbon's own reading of a typical beacon: one visited, one not, one the
# exit. True at rest, so hover has nothing left to say but "brighter".
DOT_ROW = (DOT_VISITED, DOT_UNVISITED, DOT_EXIT)


def lift(colour, hover):
    """A colour at rest, or lifted toward white for the hovered image."""
    if not hover:
        return colour
    r, g, b, a = colour
    return tuple(min(255, round(c + (255 - c) * 0.45)) for c in (r, g, b)) + (a,)


def blank():
    return Image.new("RGBA", (W, H))


def rect(px, x0, y0, x1, y1, c):
    """Filled rectangle, inclusive of both corners and clipped to the icon."""
    for y in range(max(0, y0), min(H, y1 + 1)):
        for x in range(max(0, x0), min(W, x1 + 1)):
            px[x, y] = c


def chamfered(px, x0, y0, x1, y1, line, fill, cut=2):
    """A miniature of the mod's window frame: white line, dark fill, corners cut
    at 45 degrees. cut is how far along each edge the corner begins -- 2px is
    the smallest that still reads as a cut rather than a stray pixel."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dx, dy = min(x - x0, x1 - x), min(y - y0, y1 - y)
            if dx + dy < cut:
                continue
            edge = dx == 0 or dy == 0 or dx + dy == cut
            px[x, y] = line if edge else fill


def dots(px, cy, sizes, colours, gap=2):
    """The ribbon's dots in a row, centred: square dots, as the compass draws
    them, biggest in the middle so the row reads as a bearing spread."""
    total = sum(sizes) + gap * (len(sizes) - 1)
    x = (W - total) // 2
    for size, colour in zip(sizes, colours):
        top = cy - size // 2
        rect(px, x, top, x + size - 1, top + size - 1, colour)
        x += size + gap


def cand_dots(hover):
    """Three ribbon dots in a frame: the compass, reduced to what survives 24px."""
    im = blank(); px = im.load()
    chamfered(px, 0, 0, W - 1, H - 1, lift(LINE_REST, hover),
              FILL_HOVER if hover else FILL)
    dots(px, H // 2, (3, 5, 3), tuple(lift(c, hover) for c in DOT_ROW))
    return im


def cand_box(hover):
    """The name box: a frame with a line of text in it."""
    im = blank(); px = im.load()
    chamfered(px, 0, 1, W - 1, H - 2, lift(LINE_REST, hover),
              FILL_HOVER if hover else FILL)
    rect(px, 5, H // 2 - 1, W - 6, H // 2, lift(DOT_UNVISITED, hover))
    return im


def cand_glow(hover):
    """The dots on the frame's blue glow rather than its fill, so the icon reads
    as a piece of the window it belongs to."""
    im = blank(); px = im.load()
    rect(px, 0, 0, W - 1, H - 1, GLOW if not hover else (GLOW[0], GLOW[1], GLOW[2], 190))
    rect(px, 0, 0, W - 1, 0, lift(LINE_REST, hover))
    rect(px, 0, H - 1, W - 1, H - 1, lift(LINE_REST, hover))
    dots(px, H // 2, (3, 5, 3), tuple(lift(c, hover) for c in DOT_ROW))
    return im


CANDIDATES = {
    "dots": (cand_dots, "the ribbon's three dots, nothing else"),
    "box": (cand_box, "the name box, with a line of text in it"),
    "glow": (cand_glow, "dots on the frame's blue glow"),
}

ZOOM = 8
PAD = 10
# FTL's HUD behind the strip is near-black; judging the icons on white would
# flatter the dark fills.
BACKDROP = (14, 16, 20, 255)


def sheet():
    """One row per candidate: resting and hovered, magnified, then actual size."""
    rows = len(CANDIDATES)
    cell_w, cell_h = W * ZOOM, H * ZOOM
    width = PAD * 4 + cell_w * 2 + W * 3
    height = PAD + rows * (cell_h + PAD)
    im = Image.new("RGBA", (width, height), BACKDROP)
    for i, (name, (draw, _)) in enumerate(sorted(CANDIDATES.items())):
        y = PAD + i * (cell_h + PAD)
        for j, hover in enumerate((False, True)):
            art = draw(hover)
            x = PAD + j * (cell_w + PAD)
            im.alpha_composite(art.resize((cell_w, cell_h), Image.NEAREST), (x, y))
        # Actual size last, at the strip's own scale, which is the only size
        # that decides whether a candidate works.
        x = PAD * 3 + cell_w * 2
        im.alpha_composite(draw(False), (x, y + cell_h // 2 - H))
        im.alpha_composite(draw(True), (x, y + cell_h // 2))
    SHEET.parent.mkdir(parents=True, exist_ok=True)
    im.save(SHEET)
    order = ", ".join(sorted(CANDIDATES))
    print(f"wrote {SHEET} -- rows top to bottom: {order}")
    print("each row: resting x8, hovered x8, then both at actual 24x14")


def write(name):
    draw, _ = CANDIDATES[name]
    OUT.mkdir(parents=True, exist_ok=True)
    draw(False).save(OUT / "named_locations_on.png", optimize=True)
    draw(True).save(OUT / "named_locations_select2.png", optimize=True)
    print(f"wrote named_locations_on.png and named_locations_select2.png "
          f"({W}x{H}, candidate '{name}') to {OUT.relative_to(ROOT)}")


def main():
    arg = sys.argv[1] if sys.argv[1:] else "sheet"
    if arg == "sheet":
        sheet()
    elif arg in CANDIDATES:
        write(arg)
    else:
        sys.exit(f"unknown candidate {arg!r}; try one of: {', '.join(sorted(CANDIDATES))}, or 'sheet'")


if __name__ == "__main__":
    main()
