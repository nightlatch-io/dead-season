"""Draws the action bar art (original, CC0): a square slot frame in three
states and the bar's backing plate. Brass bevel on dark iron, in the same
palette as the rest of the interface (tools/gen_ui_art.py).
Writes assets/ui/bar/slot.png, slot_hover.png, slot_down.png, plate.png.
    python3 -I tools/gen_bar_art.py
"""
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui", "bar")
S = 128
BRASS = (201, 163, 92)
BRASS_HI = (240, 212, 150)
BRASS_LO = (110, 82, 40)


def slot(glow=0.0, down=False):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # outer brass frame with a bevel: light top-left, dark bottom-right
    # a thin brass rim (about 4 px) with a one-pixel bevel
    d.rounded_rectangle([2, 2, S - 3, S - 3], 12, fill=BRASS_LO)
    d.rounded_rectangle([2, 2, S - 4, S - 4], 12, fill=BRASS_HI if not down else BRASS)
    d.rounded_rectangle([3, 3, S - 4, S - 4], 11, fill=BRASS)
    # dark inset well
    well = (30, 28, 26) if not down else (16, 14, 13)
    d.rounded_rectangle([6, 6, S - 7, S - 7], 9, fill=(6, 5, 5))
    d.rounded_rectangle([7, 7, S - 7, S - 7], 8, fill=well)
    # inner shadow at the top of the well
    sh = Image.new("L", (S, S), 0)
    ImageDraw.Draw(sh).rounded_rectangle([7, 7, S - 7, 26], 8, fill=90 if not down else 140)
    sh = sh.filter(ImageFilter.GaussianBlur(5))
    dark = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dark.putalpha(sh)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([7, 7, S - 7, S - 7], 8, fill=255)
    dark.putalpha(Image.composite(dark.getchannel("A"), Image.new("L", (S, S), 0), mask))
    im = Image.alpha_composite(im, dark)
    if glow > 0:
        g = Image.new("L", (S, S), 0)
        ImageDraw.Draw(g).rounded_rectangle([7, 7, S - 7, S - 7], 8, outline=255, width=5)
        g = g.filter(ImageFilter.GaussianBlur(4)).point(lambda v: int(v * glow))
        gl = Image.new("RGBA", (S, S), (255, 214, 130, 0))
        gl.putalpha(Image.composite(g, Image.new("L", (S, S), 0), mask))
        im = Image.alpha_composite(im, gl)
    return im


def plate():
    w, h = 256, 128
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w - 1, h + 20], 18, fill=BRASS_LO)
    d.rounded_rectangle([2, 2, w - 3, h + 20], 16, fill=BRASS)
    d.rounded_rectangle([5, 5, w - 6, h + 20], 14, fill=(20, 18, 16, 235))
    d.line([10, 7, w - 11, 7], fill=BRASS_HI, width=1)
    return im


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    slot().save(os.path.join(OUT, "slot.png"))
    slot(glow=0.9).save(os.path.join(OUT, "slot_hover.png"))
    slot(glow=0.6, down=True).save(os.path.join(OUT, "slot_down.png"))
    plate().save(os.path.join(OUT, "plate.png"))
    print("bar art written")
