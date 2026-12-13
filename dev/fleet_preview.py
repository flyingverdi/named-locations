#!/usr/bin/env python3
"""Preview of ways to mark rebel-fleet beacons on the compass ribbon.

Draws the real frame_compass_24.png with a fixed, plausible set of dots and
varies only the fleet mark, so the choice is between marks and nothing else.
Geometry mirrors named_locations.lua exactly.
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # repo root
FRAME = os.path.join(HERE, "NamedLocations/img/named_locations/frame_compass_24.png")

GLOW = 4
HEIGHT = 24
PAD_X = 11
HELP_W, INSET, RIBBON_W = 24, 4, 135
RIBBON_DX = HELP_W + INSET + PAD_X          # from compass left edge to interior
INTERIOR = RIBBON_W - 2 * PAD_X             # 113

EXIT      = (217, 56, 56, 255)
VISITED   = (115, 115, 115, 255)
UNVISITED = (255, 255, 255, 255)
TICK      = (77, 87, 102, 255)
FLEET_RED    = (200, 40, 40, 255)
FLEET_ORANGE = (240, 140, 35, 255)

# (bearing_fraction 0..1 across the ribbon, size, colour, behind, in fleet)
DOTS = [
    (0.06, 6, VISITED,   True,  True),
    (0.28, 4, UNVISITED, True,  True),
    (0.50, 8, UNVISITED, False, False),
    (0.72, 6, EXIT,      False, False),
    (0.93, 4, VISITED,   False, True),
]


def layout():
    """Same rank/nudge pass the mod does, reduced to fixed sizes here."""
    out = []
    for frac, size, colour, behind, fleet in DOTS:
        centre = frac * (INTERIOR - 1)
        x = max(0, min(INTERIOR - size, int(centre - size / 2 + 0.5)))
        out.append(dict(x=x, size=size, colour=colour, behind=behind, fleet=fleet))
    for i in range(1, len(out)):
        clear = out[i - 1]["x"] + out[i - 1]["size"] + 2
        if out[i]["x"] < clear:
            out[i]["x"] = min(clear, INTERIOR - out[i]["size"])
    return out


def compass(mark, fleet_colour=FLEET_RED):
    im = Image.open(FRAME).convert("RGBA")
    d = ImageDraw.Draw(im)
    left = GLOW + RIBBON_DX
    top = GLOW

    # centre tick
    tx = left + (INTERIOR - 1) // 2
    d.rectangle([tx, top + 5, tx, top + HEIGHT - 6], fill=TICK)

    for dot in layout():
        s, x = dot["size"], left + dot["x"]
        y = top + (HEIGHT - s) // 2
        c = dot["colour"]
        if dot["behind"]:
            d.rectangle([x, y, x + s - 1, y], fill=c)
            d.rectangle([x, y + s - 1, x + s - 1, y + s - 1], fill=c)
            d.rectangle([x, y + 1, x, y + s - 2], fill=c)
            d.rectangle([x + s - 1, y + 1, x + s - 1, y + s - 2], fill=c)
        else:
            d.rectangle([x, y, x + s - 1, y + s - 1], fill=c)

        if not dot["fleet"] or mark == "none":
            continue
        f = fleet_colour
        if mark == "underline":            # 1px bar 2px under the dot
            d.rectangle([x, y + s + 1, x + s - 1, y + s + 1], fill=f)
        elif mark == "underbar":           # 2px bar on the ribbon's floor
            by = top + HEIGHT - 6
            d.rectangle([x, by, x + s - 1, by + 1], fill=f)
        elif mark == "ring":               # 1px outline, 1px clear of the dot
            x0, y0, x1, y1 = x - 2, y - 2, x + s + 1, y + s + 1
            d.rectangle([x0, y0, x1, y0], fill=f)
            d.rectangle([x0, y1, x1, y1], fill=f)
            d.rectangle([x0, y0 + 1, x0, y1 - 1], fill=f)
            d.rectangle([x1, y0 + 1, x1, y1 - 1], fill=f)
        elif mark == "pip":                # 2x2 above the dot
            py = y - 4
            d.rectangle([x + s // 2 - 1, py, x + s // 2, py + 1], fill=f)
        elif mark == "bracket":            # 1px tick above AND below
            d.rectangle([x, y - 3, x + s - 1, y - 3], fill=f)
            d.rectangle([x, y + s + 2, x + s - 1, y + s + 2], fill=f)
    return im


VARIANTS = [
    ("none",      FLEET_RED,    "A  no mark (today) - three dots are in the fleet"),
    ("underline", FLEET_RED,    "B  underline, red - 1px bar 2px below the dot"),
    ("underbar",  FLEET_RED,    "C  floor bar, red - 2px bar on the ribbon's floor"),
    ("ring",      FLEET_RED,    "D  ring, red - 1px outline, 1px clear of the dot"),
    ("pip",       FLEET_RED,    "E  pip, red - 2x2 above the dot"),
    ("bracket",   FLEET_RED,    "F  bracket, red - 1px tick above and below"),
    ("underline", FLEET_ORANGE, "G  underline, orange - B in orange, to part it from the exit dot"),
    ("ring",      FLEET_ORANGE, "H  ring, orange - D in orange"),
]


def build(scale):
    rows = [(compass(m, c), label) for m, c, label in VARIANTS]
    w, h = rows[0][0].size
    gap, label_h, margin = 10, 16, 12
    H = (margin + len(rows) * (h + label_h + gap)) * scale
    try:
        font = ImageFont.truetype(
            "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf", 11 * scale)
    except OSError:
        font = ImageFont.load_default()
    probe = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    text_w = max(probe.textbbox((0, 0), lb, font=font)[2] for _, lb in rows)
    W = max((w + 2 * margin) * scale, text_w + 2 * margin * scale)
    sheet = Image.new("RGBA", (W, H), (18, 20, 26, 255))
    d = ImageDraw.Draw(sheet)
    y = margin * scale
    for im, label in rows:
        d.text((margin * scale, y), label, fill=(190, 198, 212, 255), font=font)
        y += label_h * scale
        big = im.resize((w * scale, h * scale), Image.NEAREST)
        sheet.alpha_composite(big, (margin * scale, y))
        y += (h + gap) * scale
    return sheet


for scale, name in ((1, "fleet-marks.png"), (3, "fleet-marks-3x.png")):
    out_dir = os.environ.get("NL_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, name)
    build(scale).save(out)
    print("wrote", out)
