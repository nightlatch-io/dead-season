"""Draws the map markers for homestead buildings into assets/ui/map/*.png
(original artwork, CC0). Same look as tools/gen_ui_art.py: a dark slate disc,
a brass ring with a crisp black outline, and a cream pictogram.

Run with the system python3 (needs Pillow): python3 -I tools/gen_map_icons.py
Drawn at 4x and scaled down for clean anti-aliased edges.
"""
import math, os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui", "map")
S = 4
SIZE = 64

INK = (8, 9, 12, 255)
SLATE_IN = (44, 52, 64, 255)
SLATE_OUT = (22, 26, 34, 255)
BRASS = (196, 152, 84, 255)
BRASS_HI = (240, 206, 138, 255)
CREAM = (246, 232, 196, 255)
SHADOW = (8, 9, 12, 200)


def base():
    n = SIZE * S
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = n / 2
    # outline, brass ring, slate face with a soft radial shade
    d.ellipse([0, 0, n - 1, n - 1], fill=INK)
    d.ellipse([3 * S, 3 * S, n - 3 * S, n - 3 * S], fill=BRASS)
    d.arc([3 * S, 3 * S, n - 3 * S, n - 3 * S], 200, 340, fill=BRASS_HI, width=2 * S)
    r_in = c - 7 * S
    steps = 24
    for i in range(steps):
        t = i / (steps - 1)
        r = r_in * (1 - t * 0.98)
        col = tuple(int(SLATE_OUT[k] + (SLATE_IN[k] - SLATE_OUT[k]) * t) for k in range(3)) + (255,)
        d.ellipse([c - r, c - r, c + r, c + r], fill=col)
    return img, d


def P(pts):
    """Pictogram coords are on a 0..64 grid; scale to the 4x canvas."""
    return [(x * S, y * S) for x, y in pts]


def R(x0, y0, x1, y1):
    return [x0 * S, y0 * S, x1 * S, y1 * S]


def draw_icon(name, fn):
    img, d = base()
    # pictogram with a 1px drop shadow for contrast on the slate face
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    fn(sd, SHADOW, (0, 0, 0, 0))
    img.alpha_composite(shadow, (S, S))
    fn(d, CREAM, SLATE_IN)
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, name + ".png"))


def farmhouse(d, f, bg):
    d.polygon(P([(16, 31), (32, 17), (48, 31)]), fill=f)
    d.rectangle(R(40, 18, 44, 27), fill=f)          # chimney
    d.rectangle(R(20, 30, 44, 47), fill=f)
    d.rectangle(R(29, 37, 35, 47), fill=bg)         # door


def well(d, f, bg):
    d.polygon(P([(18, 25), (32, 16), (46, 25)]), fill=f)  # little roof
    d.rectangle(R(21, 24, 24, 38), fill=f)
    d.rectangle(R(40, 24, 43, 38), fill=f)
    d.line(P([(22, 27), (42, 27)]), fill=f, width=S * 2)   # crank bar
    d.line(P([(32, 27), (32, 31)]), fill=f, width=S)       # rope
    d.polygon(P([(29, 31), (35, 31), (34, 36), (30, 36)]), fill=f)  # bucket
    d.ellipse(R(15, 37, 49, 43), fill=f)                   # round stone rim
    d.rectangle(R(15, 40, 49, 48), fill=f)
    d.ellipse(R(15, 45, 49, 51), fill=f)
    d.ellipse(R(19, 38, 45, 42), fill=bg)


def garden(d, f, bg):
    d.line(P([(32, 47), (32, 26)]), fill=f, width=3 * S)
    d.polygon(P([(31, 34), (24, 34), (17, 29), (15, 23), (22, 24), (28, 27)]), fill=f)   # left leaf
    d.polygon(P([(33, 28), (37, 21), (44, 16), (50, 15), (48, 22), (41, 27)]), fill=f)   # right leaf
    d.rounded_rectangle(R(18, 44, 46, 49), radius=2 * S, fill=f)


def barn(d, f, bg):
    d.polygon(P([(15, 31), (22, 21), (32, 16), (42, 21), (49, 31), (49, 48), (15, 48)]), fill=f)
    d.rectangle(R(24, 32, 40, 48), fill=bg)
    d.line(P([(24, 32), (40, 48)]), fill=f, width=2 * S)
    d.line(P([(40, 32), (24, 48)]), fill=f, width=2 * S)
    d.rectangle(R(29, 23, 35, 28), fill=bg)         # hay door


def workshop(d, f, bg):
    # hammer, angled
    d.line(P([(22, 46), (38, 26)]), fill=f, width=4 * S)
    d.polygon(P([(31, 20), (41, 13), (49, 23), (39, 30)]), fill=f)
    d.polygon(P([(39, 30), (49, 23), (51, 26), (41, 33)]), fill=bg)


def watchtower(d, f, bg):
    d.polygon(P([(22, 22), (32, 13), (42, 22)]), fill=f)    # roof
    d.rectangle(R(23, 22, 41, 29), fill=f)                  # lookout
    d.rectangle(R(27, 24, 37, 27), fill=bg)
    d.line(P([(26, 29), (21, 49)]), fill=f, width=3 * S)    # legs
    d.line(P([(38, 29), (43, 49)]), fill=f, width=3 * S)
    d.line(P([(25, 36), (40, 44)]), fill=f, width=2 * S)    # brace
    d.line(P([(39, 36), (24, 44)]), fill=f, width=2 * S)


def bunkhouse(d, f, bg):
    # bunk bed: two mattresses on a frame
    d.rectangle(R(16, 17, 20, 49), fill=f)
    d.rectangle(R(44, 17, 48, 49), fill=f)
    d.rectangle(R(16, 25, 48, 30), fill=f)
    d.rectangle(R(16, 39, 48, 44), fill=f)
    d.ellipse(R(21, 19, 28, 25), fill=f)                     # pillows
    d.ellipse(R(21, 33, 28, 39), fill=f)


def smokehouse(d, f, bg):
    d.polygon(P([(18, 33), (32, 23), (46, 33)]), fill=f)
    d.rectangle(R(21, 32, 43, 48), fill=f)
    d.rectangle(R(29, 38, 35, 48), fill=bg)
    for i, x in enumerate((26, 34)):                         # smoke wisps
        d.arc(R(x - 3, 9 + i * 2, x + 5, 17 + i * 2), 90, 270, fill=f, width=2 * S)
        d.arc(R(x - 1, 14 + i * 2, x + 7, 22 + i * 2), 270, 90, fill=f, width=2 * S)


def woodshed(d, f, bg):
    # a stack of log ends
    for cx, cy in ((24, 42), (40, 42), (32, 29)):
        d.ellipse(R(cx - 8, cy - 8, cx + 8, cy + 8), fill=f)
        d.ellipse(R(cx - 4, cy - 4, cx + 4, cy + 4), outline=bg, width=S * 2)


def infirmary(d, f, bg):
    d.rectangle(R(27, 15, 37, 49), fill=f)
    d.rectangle(R(15, 27, 49, 37), fill=f)


def plan_table(d, f, bg):
    # an unrolled map with a pin
    d.polygon(P([(14, 22), (25, 18), (39, 22), (50, 18), (50, 44), (39, 48), (25, 44), (14, 48)]), fill=f)
    d.line(P([(25, 18), (25, 44)]), fill=bg, width=S * 2)
    d.line(P([(39, 22), (39, 48)]), fill=bg, width=S * 2)
    d.ellipse(R(28, 26, 36, 34), fill=bg)
    d.ellipse(R(30, 28, 34, 32), fill=f)


def stash(d, f, bg):
    # a chest
    d.rounded_rectangle(R(15, 20, 49, 31), radius=5 * S, fill=f)
    d.rectangle(R(15, 32, 49, 48), fill=f)
    d.line(P([(15, 31), (49, 31)]), fill=bg, width=S * 2)
    d.rectangle(R(29, 28, 35, 36), fill=bg)


def gate(d, f, bg):
    d.rectangle(R(14, 17, 19, 49), fill=f)                  # posts
    d.rectangle(R(45, 17, 50, 49), fill=f)
    for x in (22, 28, 36, 42):                              # planks
        d.rectangle(R(x - 2, 22, x + 1, 47), fill=f)
    d.line(P([(20, 26), (44, 26)]), fill=f, width=2 * S)
    d.line(P([(20, 42), (44, 42)]), fill=f, width=2 * S)


ICONS = {
    "farmhouse": farmhouse, "well": well, "garden": garden, "barn": barn, "workshop": workshop,
    "watchtower": watchtower, "bunkhouse": bunkhouse, "smokehouse": smokehouse, "woodshed": woodshed,
    "infirmary": infirmary, "plan_table": plan_table, "stash": stash, "gate": gate,
}


def main():
    for name, fn in ICONS.items():
        draw_icon(name, fn)
    print("wrote %d icons to %s" % (len(ICONS), OUT))


if __name__ == "__main__":
    main()
