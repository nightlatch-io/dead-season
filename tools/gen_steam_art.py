#!/usr/bin/env python3
"""Builds Steam library artwork for a non-Steam shortcut, from in-game renders.

Renders come from:  godot --path . -- --dev-shots=raw_assets/steam_renders --steam
Writes assets/steam/: capsule.png 600x900, wide.png 920x430, hero.png 1920x620,
logo.png (transparent), icon.png 256x256. Original art (CC0, our own renders);
the title font is in assets/fonts (OFL).
"""
import os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "raw_assets", "steam_renders")
OUT = os.path.join(ROOT, "assets", "steam")
FONT = os.path.join(ROOT, "assets", "fonts", "title.ttf")
BODY = os.path.join(ROOT, "assets", "fonts", "heading.ttf")
GOLD = (209, 168, 92)
BLOOD = (64, 5, 0)
TAG = "Hold the homestead. Survive the seasons."


def grade(im):
    """Darker, warmer, a touch more contrast, vignette and fine grain."""
    im = im.convert("RGB")
    im = ImageEnhance.Contrast(im).enhance(1.12)
    im = ImageEnhance.Color(im).enhance(0.9)
    im = ImageEnhance.Brightness(im).enhance(0.92)
    w, h = im.size
    vig = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(vig)
    d.ellipse((-w * 0.25, -h * 0.25, w * 1.25, h * 1.25), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(min(w, h) * 0.18))
    dark = Image.new("RGB", (w, h), (8, 5, 4))
    im = Image.composite(im, dark, vig)
    rnd = random.Random(7)
    noise = Image.effect_noise((w, h), 18).convert("RGB")
    return Image.blend(im, noise, 0.04)


def cover(im, w, h, cx=0.5, cy=0.5):
    """Scale to fill w x h, then crop around (cx, cy) as fractions of the image."""
    s = max(w / im.width, h / im.height)
    im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
    x = min(max(0, round(im.width * cx - w / 2)), im.width - w)
    y = min(max(0, round(im.height * cy - h / 2)), im.height - h)
    return im.crop((x, y, x + w, y + h))


def shade(im, top=0.0, bottom=0.6, left=0.0):
    """Darkening gradients so text sits on a calm background."""
    w, h = im.size
    g = Image.new("L", (w, h), 0)
    px = g.load()
    for y in range(h):
        t = y / h
        vb = max(0.0, (t - (1 - bottom)) / bottom) if bottom else 0
        vt = max(0.0, (top - t) / top) if top else 0
        for x in range(w):
            vl = max(0.0, (left - x / w) / left) if left else 0
            px[x, y] = int(255 * min(1.0, max(vb, vt, vl) ** 1.3 * 0.92))
    return Image.composite(Image.new("RGB", (w, h), (6, 3, 2)), im, g)


def logo(width):
    """DEAD SEASON in the title font: gold, dark red drop shadow, thin outline."""
    size = 200
    f = ImageFont.truetype(FONT, size)
    l, t, r, b = f.getbbox("DEAD SEASON")
    pad = 40
    im = Image.new("RGBA", (r - l + pad * 2, b - t + pad * 2), (0, 0, 0, 0))
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((pad - l + 10, pad - t + 10), "DEAD SEASON", font=f, fill=BLOOD + (235,),
                            stroke_width=10, stroke_fill=BLOOD + (235,))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)))
    ImageDraw.Draw(im).text((pad - l, pad - t), "DEAD SEASON", font=f, fill=GOLD + (255,),
                            stroke_width=3, stroke_fill=(40, 22, 10, 255))
    s = width / im.width
    return im.resize((width, round(im.height * s)), Image.LANCZOS)


def paste_logo(base, width, x, y):
    lg = logo(width)
    base = base.convert("RGBA")
    base.alpha_composite(lg, (round(x - lg.width / 2), round(y - lg.height / 2)))
    return base, lg


def tagline(base, text, size, x, y):
    f = ImageFont.truetype(BODY, size)
    d = ImageDraw.Draw(base)
    w = d.textlength(text, font=f)
    d.text((x - w / 2, y), text, font=f, fill=(226, 214, 190, 255), stroke_width=2, stroke_fill=(10, 5, 3, 255))


def main():
    os.makedirs(OUT, exist_ok=True)
    wide_src = Image.open(os.path.join(SRC, "k1_market_dusk.png"))
    close_src = Image.open(os.path.join(SRC, "k4_market_close.png"))

    hero = grade(cover(wide_src, 1920, 620, 0.42, 0.36))
    hero.save(os.path.join(OUT, "hero.png"), optimize=True)

    wide = shade(grade(cover(wide_src, 920, 430, 0.40, 0.33)), bottom=0.55)
    wide, _ = paste_logo(wide, 760, 460, 330)
    wide.convert("RGB").save(os.path.join(OUT, "wide.png"), optimize=True)

    cap = shade(grade(cover(wide_src, 600, 900, 0.56, 0.5)), top=0.0, bottom=0.45)
    cap, lg = paste_logo(cap, 540, 300, 735)
    tagline(cap, TAG, 22, 300, 735 + lg.height / 2 + 4)
    cap.convert("RGB").save(os.path.join(OUT, "capsule.png"), optimize=True)

    logo(1280).save(os.path.join(OUT, "logo.png"), optimize=True)

    icon = Image.open(os.path.join(SRC, "icon256.png")).convert("RGBA").resize((256, 256), Image.LANCZOS)
    icon.save(os.path.join(OUT, "icon.png"), optimize=True)
    print("wrote", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
