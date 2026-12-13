#!/usr/bin/env python3
"""Redraws FTL's window frame (img/window_base.png) at a smaller scale.

FTL's WindowFrame has fixed 18px corners, which is why the box can't go below
~56px without the corner glows smearing together. This rebuilds the same art
-- blue outer glow, white line, 45-degree corners, dark fill that brightens
toward the edge -- from measured profiles, so it can be drawn at any scale.

    python3 gen_frames.py check     redraw at full scale and diff against FTL's
    python3 gen_frames.py           write the small frames the mod ships

Output is one PNG per box height, since the box only ever changes height.
Needs Pillow (dev/venv has it).
"""
import os
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "NamedLocations" / "img" / "named_locations"
# FTL's own window art, read only by `check`; it is not shipped. Point FTL_ART
# at img/window_base.png from an unpacked ftl.dat.
FTL_ART = Path(os.environ.get("FTL_ART", "window_base.png"))

# Measured from window_base.png, 1px steps.
GLOW_RGB = (121, 168, 255)
GLOW_ALPHA = [95, 60, 34, 18, 9, 4, 2]           # outward from the line
LINE = (255, 255, 255, 255)
FILL = [(80, 115, 175, 239), (66, 97, 147, 236), (53, 79, 120, 233),
        (42, 66, 98, 231), (34, 56, 82, 230), (28, 50, 72, 230),
        (26, 47, 67, 230), (24, 46, 65, 230)]    # inward from the line
FILL_CORE = (23, 44, 62, 230)

# Full-scale geometry, also measured: 7px glow, 4px line, and the corner cut
# begins 12px along each edge from the line's outer corner. Along the diagonal
# a pixel step moves 2 units of x+y, hence the divisor.
FULL = {"glow": 7, "line": 4, "chamfer": 12}
DIAG_DIV = 2

# The small frame. Half scale keeps a 2px line, which is the thinnest that
# still reads as FTL's border rather than a hairline.
SCALE = 0.5
# FRAME_MIN/MAX_HEIGHT in the mod. The floor is art, not taste: the corner cut
# is 6px, so below 14 the left and right flats vanish and the box stops reading
# as a frame. 20 leaves an 8px flat, which still does (2026-09-15, when the
# release's name box was allowed to shrink).
HEIGHTS = range(20, 101)
# The compass: one box holding the "?" help pane and the dot ribbon, divided by
# a line of the frame's own weight (user, 2026-09-15 -- it was a separate
# octagonal tab with a 4px gap, and the gap was never confirmed in game). The
# total width is what the tab, the gap and the ribbon used to span, so the
# compass keeps the same footprint and the dots do not move:
#   HELP_WIDTH 24 + RIBBON_INSET 4 + RIBBON_WIDTH 135 = 163
# COMPASS_WIDTH/HELP_WIDTH/RIBBON_HEIGHT are COMPASS_WIDTH/HELP_WIDTH/
# CONN_HEIGHT in the mod -- change one and regenerate.
RIBBON_HEIGHT = 24
HELP_WIDTH = 24                                  # line's left edge to the divider
RIBBON_INSET = 4
RIBBON_WIDTH = 135
EXIT_WIDTH = 24                                  # the jumps-to-exit pane, mirroring HELP
DIVIDER_WIDTH = int(FULL["line"] * SCALE)        # the frame's own line weight, 2px
# The right end mirrors the left exactly, divider and all, so the two panes
# match and nothing between them moves:
#   [help 24][div 2][2][ribbon 135][2][div 2][exit 24] = 191
COMPASS_WIDTH = HELP_WIDTH + RIBBON_INSET + RIBBON_WIDTH + RIBBON_INSET + EXIT_WIDTH

# A pane's fill: FTL's blue gradient converted to its own grey, so the pane
# reads as a separate part of the same window rather than a stain on it
# (user picked this over a dimmed blue and over no divider, 2026-09-15).
def shade(rgba):
    r, g, b, a = rgba
    y = round(0.299 * r + 0.587 * g + 0.114 * b)
    return (y, y, y, a)


def lerp_profile(profile, u, past):
    """Sample a 1px-step profile at fractional position u (1 = first entry)."""
    i = u - 1
    if i <= 0:
        return profile[0]
    if i >= len(profile) - 1:
        return past if i >= len(profile) else profile[-1]
    lo, t = int(i), i - int(i)
    a, b = profile[lo], profile[lo + 1]
    if isinstance(a, tuple):
        return tuple(round(x + (y - x) * t) for x, y in zip(a, b))
    return round(a + (b - a) * t)


def panes(help_w, exit_w, total_w):
    """The compass's shaded panes as (first, last, divider) spans in line-space:
    the help pane at the left edge with its divider on the right, the exit pane
    at the right edge with its divider on the left."""
    out = []
    if help_w:
        out.append((0, help_w, help_w))
    if exit_w:
        start = total_w - exit_w
        out.append((start, total_w, start - DIVIDER_WIDTH))
    return out


def render(line_w, line_h, scale, chamfer=None, shaded=()):
    """Frame whose white line's outer edge spans line_w x line_h. chamfer, in
    output pixels, overrides the measured corner cut. shaded is a list of
    (first, last, divider) spans from panes(): each greys that stretch of fill
    and draws a divider. Both are baked into the image so they follow the
    45-degree corner cuts exactly; painting them on at runtime would square the
    corners off."""
    glow = round(FULL["glow"] * scale)
    line = FULL["line"] * scale
    if chamfer is None:
        chamfer = FULL["chamfer"] * scale
    w, h = line_w + 2 * glow, line_h + 2 * glow
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            dx = min(x, w - 1 - x) - glow
            dy = min(y, h - 1 - y) - glow
            d = min(dx, dy, (dx + dy - chamfer) / DIAG_DIV)
            if d < 0:
                a = lerp_profile(GLOW_ALPHA, -d / scale, 0)
                px[x, y] = GLOW_RGB + (a,) if a > 0 else (0, 0, 0, 0)
            elif d < line:
                px[x, y] = LINE
            else:
                c = lerp_profile(FILL, (d - line + 1) / scale, FILL_CORE)
                ix = x - glow                    # 0..line_w-1 across the line
                for first, last, divider in shaded:
                    if divider <= ix < divider + DIVIDER_WIDTH:
                        c = LINE
                    elif first <= ix < last:
                        c = shade(c)
                px[x, y] = c
    return im, glow


def check():
    ref = Image.open(FTL_ART).convert("RGBA")
    mine, _ = render(ref.width - 14, ref.height - 14, 1.0)
    a, b = ref.load(), mine.load()
    diffs = []
    for y in range(ref.height):
        for x in range(ref.width):
            # compare premultiplied colour, so fully transparent pixels match
            pa = [c * a[x, y][3] / 255 for c in a[x, y][:3]] + [a[x, y][3]]
            pb = [c * b[x, y][3] / 255 for c in b[x, y][:3]] + [b[x, y][3]]
            diffs.append(max(abs(p - q) for p, q in zip(pa, pb)))
    bad = sum(d > 24 for d in diffs)
    print(f"full-scale redraw vs {FTL_ART.name}: mean diff {sum(diffs) / len(diffs):.1f}/255, "
          f"{bad} of {len(diffs)} pixels off by more than 24")
    return mine


def main():
    if sys.argv[1:] == ["check"]:
        check()
        return
    OUT.mkdir(parents=True, exist_ok=True)
    for pattern in ("frame_small_*.png", "frame_compass_*.png", "frame_hover_*.png",
                    "frame_ribbon_*.png", "frame_tab_*.png"):   # the last two are retired
        for old in OUT.glob(pattern):
            old.unlink()
    for height in HEIGHTS:
        im, glow = render(121, height, SCALE)
        im.save(OUT / f"frame_small_{height}.png", optimize=True)
    im, _ = render(COMPASS_WIDTH, RIBBON_HEIGHT, SCALE,
                   shaded=panes(HELP_WIDTH, EXIT_WIDTH, COMPASS_WIDTH))
    im.save(OUT / f"frame_compass_{RIBBON_HEIGHT}.png", optimize=True)
    # The hover name box: the compass's width with no pane, so the two line up
    # as a column (user, 2026-09-15).
    im, _ = render(COMPASS_WIDTH, RIBBON_HEIGHT, SCALE)
    im.save(OUT / f"frame_hover_{RIBBON_HEIGHT}.png", optimize=True)
    print(f"wrote {len(HEIGHTS)} frames to {OUT.relative_to(ROOT)} "
          f"(121px wide, heights {HEIGHTS.start}-{HEIGHTS.stop - 1}, glow margin {glow}px) "
          f"plus frame_compass_{RIBBON_HEIGHT}.png ({COMPASS_WIDTH}px wide, "
          f"{HELP_WIDTH}px help pane, {EXIT_WIDTH}px exit pane) "
          f"and frame_hover_{RIBBON_HEIGHT}.png ({COMPASS_WIDTH}px wide)")


if __name__ == "__main__":
    main()
