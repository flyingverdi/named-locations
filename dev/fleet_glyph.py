#!/usr/bin/env python3
"""Fleet-occupied beacons drawn as a GLYPH in place of the dot: X and "!".

Same five connections in every row -- two behind you (hollow), one exit (red),
one new (white) -- with three of them in the fleet. Geometry from
named_locations.lua; the frame is the shipped art.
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
FLEET_RED = (214, 48, 48, 255)
PANE      = (23, 44, 62, 255)          # sampled from the ribbon pane

DOTS = [
    (0.06, 6, VISITED,   True,  True),
    (0.28, 4, UNVISITED, True,  True),
    (0.50, 8, UNVISITED, False, False),
    (0.72, 6, EXIT,      False, False),
    (0.93, 4, VISITED,   False, True),
]


def layout():
    out = []
    for frac, size, colour, behind, fleet in DOTS:
        centre = frac * (INTERIOR - 1)
        x = max(0, min(INTERIOR - size, int(centre - size / 2 + 0.5)))
        out.append(dict(x=x, size=size, colour=colour, behind=behind,
                        fleet=fleet, centre=centre))
    for i in range(1, len(out)):
        clear = out[i - 1]["x"] + out[i - 1]["size"] + 2
        if out[i]["x"] < clear:
            out[i]["x"] = min(clear, INTERIOR - out[i]["size"])
    return out


def px(d, x, y, c):
    d.rectangle([x, y, x, y], fill=c)


def draw_dot(d, x, y, s, c, behind):
    if behind:
        d.rectangle([x, y, x + s - 1, y], fill=c)
        d.rectangle([x, y + s - 1, x + s - 1, y + s - 1], fill=c)
        d.rectangle([x, y + 1, x, y + s - 2], fill=c)
        d.rectangle([x + s - 1, y + 1, x + s - 1, y + s - 2], fill=c)
    else:
        d.rectangle([x, y, x + s - 1, y + s - 1], fill=c)


def draw_x(d, x, y, s, c, thick=False):
    for i in range(s):
        px(d, x + i, y + i, c)
        px(d, x + i, y + s - 1 - i, c)
        if thick and i < s - 1:
            px(d, x + i + 1, y + i, c)
            px(d, x + i + 1, y + s - 1 - i, c)


def draw_bang(d, cx, top, h, c, w=1):
    """An exclamation mark: stem, 1px gap, then the point."""
    stem = h - 2
    d.rectangle([cx, top, cx + w - 1, top + stem - 1], fill=c)
    d.rectangle([cx, top + h - 1, cx + w - 1, top + h - 1], fill=c)


def compass(style):
    im = Image.open(FRAME).convert("RGBA")
    d = ImageDraw.Draw(im)
    left, top = GLOW + RIBBON_DX, GLOW
    tx = left + (INTERIOR - 1) // 2
    d.rectangle([tx, top + 5, tx, top + HEIGHT - 6], fill=TICK)

    for dot in layout():
        s, x = dot["size"], left + dot["x"]
        y = top + (HEIGHT - s) // 2
        c, behind, fleet = dot["colour"], dot["behind"], dot["fleet"]

        if not fleet or style == "none":
            draw_dot(d, x, y, s, c, behind)
            continue

        if style == "x_own":                    # X at the dot's size and colour
            draw_x(d, x, y, s, c)
        elif style == "x_red":                  # X at the dot's size, always red
            draw_x(d, x, y, s, FLEET_RED)
        elif style == "x_floor6":               # X, never smaller than 6
            g = max(s, 6)
            gx = x - (g - s) // 2
            draw_x(d, gx, top + (HEIGHT - g) // 2, g, c)
        elif style == "x_weight":               # X, 2px strokes if ahead
            draw_x(d, x, y, s, c, thick=not behind)
        elif style == "x_cut":                  # the dot, with an X cut out of it
            draw_dot(d, x, y, s, c, behind)
            draw_x(d, x, y, s, PANE)
        elif style == "bang_own":               # "!" the dot's height and colour
            draw_bang(d, x + s // 2 - 1, y, s, c, w=2 if s >= 6 else 1)
        elif style == "bang_red":               # "!" the dot's height, always red
            draw_bang(d, x + s // 2 - 1, y, s, FLEET_RED, w=2 if s >= 6 else 1)
        elif style == "bang_tall":              # "!" a fixed 10 tall, dot's colour
            h = 10
            draw_bang(d, x + s // 2 - 1, top + (HEIGHT - h) // 2, h, c, w=2)
        elif style == "bang_above":             # the dot kept, small "!" above it
            draw_dot(d, x, y, s, c, behind)
            draw_bang(d, x + s // 2, y - 7, 6, FLEET_RED, w=1)
    return im


VARIANTS = [
    ("none",      "A   no mark (today) - the 1st, 2nd and 5th dots are in the fleet"),
    ("x_own",     "I   X replaces the dot, dot's own colour and size"),
    ("x_red",     "J   X replaces the dot, always fleet red"),
    ("x_floor6",  "K   X replaces the dot, never smaller than 6 (so the 4px ones read)"),
    ("x_weight",  "L   X replaces the dot, 2px strokes ahead / 1px behind (keeps that channel)"),
    ("x_cut",     "M   the dot kept, an X cut out of it (keeps colour, size AND hollow)"),
    ("bang_own",  "N   ! replaces the dot, dot's own colour, dot's height"),
    ("bang_red",  "O   ! replaces the dot, always fleet red"),
    ("bang_tall", "P   ! replaces the dot, fixed 10 tall, dot's own colour"),
    ("bang_above","Q   the dot kept, a small red ! above it"),
]


def build(scale):
    rows = [(compass(s), lb) for s, lb in VARIANTS]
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


for scale, name in ((1, "fleet-glyphs.png"), (3, "fleet-glyphs-3x.png")):
    out_dir = os.environ.get("NL_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, name)
    build(scale).save(out)
    print("wrote", out)
