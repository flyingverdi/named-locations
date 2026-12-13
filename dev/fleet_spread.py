#!/usr/bin/env python3
"""Parting the three distance ranks apart (one fleet beacon at EACH rank) when the fleet glyph is a "!".

N+2w gives heights 6/8/10 at a 2px stem and the 6 and the 8 read alike. These
rows widen the spread: by height, by stem width, or by both. Geometry from
named_locations.lua; frame is the shipped art.
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # repo root
FRAME = os.path.join(HERE, "NamedLocations/img/named_locations/frame_compass_24.png")

GLOW, HEIGHT, PAD_X = 4, 24, 11
HELP_W, INSET, RIBBON_W = 24, 4, 135
RIBBON_DX = HELP_W + INSET + PAD_X
INTERIOR = RIBBON_W - 2 * PAD_X

EXIT      = (217, 56, 56, 255)
VISITED   = (115, 115, 115, 255)
UNVISITED = (255, 255, 255, 255)
TICK      = (77, 87, 102, 255)

# rank index 0 = nearest (8px dot), 1 = middle (6px), 2 = furthest (4px)
DOTS = [
    (0.06, 6, VISITED,   True,  True),
    (0.28, 4, UNVISITED, True,  True),
    (0.50, 8, UNVISITED, False, True),
    (0.72, 6, EXIT,      False, False),
    (0.93, 4, VISITED,   False, True),
]
RANK = {8: 0, 6: 1, 4: 2}


def layout():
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


def draw_dot(d, x, y, s, c, behind):
    if behind:
        d.rectangle([x, y, x + s - 1, y], fill=c)
        d.rectangle([x, y + s - 1, x + s - 1, y + s - 1], fill=c)
        d.rectangle([x, y + 1, x, y + s - 2], fill=c)
        d.rectangle([x + s - 1, y + 1, x + s - 1, y + s - 2], fill=c)
    else:
        d.rectangle([x, y, x + s - 1, y + s - 1], fill=c)


def draw_bang(d, left, top, h, w, c):
    stem = h - 2                       # stem, 1px gap, 1px point
    d.rectangle([left, top, left + w - 1, top + stem - 1], fill=c)
    d.rectangle([left, top + h - 1, left + w - 1, top + h - 1], fill=c)


def compass(heights, widths):
    im = Image.open(FRAME).convert("RGBA")
    d = ImageDraw.Draw(im)
    left, top = GLOW + RIBBON_DX, GLOW
    tx = left + (INTERIOR - 1) // 2
    d.rectangle([tx, top + 5, tx, top + HEIGHT - 6], fill=TICK)

    for dot in layout():
        s, x, c = dot["size"], left + dot["x"], dot["colour"]
        if not dot["fleet"]:
            draw_dot(d, x, top + (HEIGHT - s) // 2, s, c, dot["behind"])
            continue
        r = RANK[s]
        h, w = heights[r], widths[r]
        gx = x + (s - w) // 2          # centred on the dot's own span
        draw_bang(d, gx, top + (HEIGHT - h) // 2, h, w, c)
    return im


#            nearest, middle, furthest      (dot sizes 8, 6, 4)
VARIANTS = [
    ((10, 8, 6), (2, 2, 2), "N+2w   where we are - heights 10/8/6, every stem 2px"),
    ((12, 9, 6), (2, 2, 2), "S1     height spread widened to 3px steps - 12/9/6, stems 2px"),
    ((13, 9, 5), (2, 2, 2), "S2     spread wider still - 13/9/5, stems 2px"),
    ((10, 8, 6), (4, 3, 2), "S3     N+2w heights, WIDTH carries the rank - 4/3/2px stems"),
    ((12, 9, 6), (3, 2, 2), "S4     3px steps AND a fat nearest stem - 12/9/6, 3/2/2px"),
    ((12, 9, 6), (4, 3, 2), "S5     both channels move together - 12/9/6, 4/3/2px"),
    ((10, 8, 6), (3, 2, 1), "S6     N+2w heights, stems 3/2/1 (the smallest goes thin again)"),
]


def build(scale):
    rows = [(compass(h, w), lb) for h, w, lb in VARIANTS]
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
        sheet.alpha_composite(im.resize((w * scale, h * scale), Image.NEAREST),
                              (margin * scale, y))
        y += (h + gap) * scale
    return sheet


for scale, name in ((1, "fleet-bang-spread.png"), (3, "fleet-bang-spread-3x.png")):
    out_dir = os.environ.get("NL_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, name)
    build(scale).save(out)
    print("wrote", out)
