"""Draws controller button icons into assets/ui/pad/*.png (original artwork, CC0).

Xbox-layout prompts: coloured face buttons (A green, B red, X blue, Y yellow),
bumpers, triggers, sticks, the d-pad and the View / Menu buttons, plus keycaps
for the keyboard. Drawn at 4x and scaled to 64 px.
Run: python3 -I tools/gen_pad_glyphs.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui", "pad")
FONT = os.path.join(ROOT, "assets", "fonts", "body_bold.ttf")
S = 4
N = 64 * S
BODY = (28, 30, 36, 255)
RIM = (6, 7, 9, 255)
LIGHT = (236, 236, 240, 255)
COL = {"a": (96, 196, 72), "b": (226, 74, 64), "x": (64, 132, 232), "y": (240, 196, 48)}


def font(px):
    return ImageFont.truetype(FONT, px * S)


def text_c(d, cx, cy, txt, px, fill):
    f = font(px)
    b = d.textbbox((0, 0), txt, font=f)
    d.text((cx - (b[0] + b[2]) / 2, cy - (b[1] + b[3]) / 2), txt, font=f, fill=fill)


def save(img, name, w=64):
    os.makedirs(OUT, exist_ok=True)
    img.resize((w, int(w * img.height / img.width)), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def canvas(w=N, h=N):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def face(letter):
    img = canvas()
    d = ImageDraw.Draw(img)
    m = 3 * S
    d.ellipse((m, m, N - m, N - m), fill=RIM)
    d.ellipse((m + 3 * S, m + 3 * S, N - m - 3 * S, N - m - 3 * S), fill=BODY)
    c = COL[letter]
    text_c(d, N / 2, N / 2 + S, letter.upper(), 36, c + (255,))
    save(img, letter)


def pill(name, label, trigger=False):
    w, h = N * 3 // 2, N
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    m = 3 * S
    if trigger:
        d.rounded_rectangle((m, m, w - m, h - m), radius=22 * S, fill=RIM)
        d.rounded_rectangle((m + 3 * S, m + 3 * S, w - m - 3 * S, h - m - 3 * S), radius=19 * S, fill=BODY)
    else:
        d.rounded_rectangle((m, h * 0.2, w - m, h * 0.8), radius=12 * S, fill=RIM)
        d.rounded_rectangle((m + 3 * S, h * 0.2 + 3 * S, w - m - 3 * S, h * 0.8 - 3 * S), radius=10 * S, fill=BODY)
    text_c(d, w / 2, h / 2 + S, label, 26, LIGHT)
    save(img, name, 96)


def stick(name, label, click=False):
    img = canvas()
    d = ImageDraw.Draw(img)
    m = 3 * S
    d.ellipse((m, m, N - m, N - m), fill=RIM)
    d.ellipse((m + 3 * S, m + 3 * S, N - m - 3 * S, N - m - 3 * S), fill=(48, 50, 58, 255))
    d.ellipse((m + 11 * S, m + 11 * S, N - m - 11 * S, N - m - 11 * S), fill=BODY)
    text_c(d, N / 2, N / 2 + S, label, 24 if not click else 20, LIGHT)
    if click:
        # small "press" arrow under the label
        cx, cy = N / 2, N - 13 * S
        d.polygon([(cx - 5 * S, cy - 4 * S), (cx + 5 * S, cy - 4 * S), (cx, cy + 2 * S)], fill=LIGHT)
    save(img, name)


def dpad(name, hi):
    img = canvas()
    d = ImageDraw.Draw(img)
    a, b = 21 * S, 43 * S
    m = 4 * S
    d.rounded_rectangle((a - 3 * S, m - 3 * S, b + 3 * S, N - m + 3 * S), radius=6 * S, fill=RIM)
    d.rounded_rectangle((m - 3 * S, a - 3 * S, N - m + 3 * S, b + 3 * S), radius=6 * S, fill=RIM)
    d.rectangle((a, m, b, N - m), fill=BODY)
    d.rectangle((m, a, N - m, b), fill=BODY)
    arms = {"up": (a, m, b, a), "down": (a, b, b, N - m), "left": (m, a, a, b), "right": (b, a, N - m, b)}
    if hi:
        d.rectangle(arms[hi], fill=(232, 198, 106, 255))
    save(img, name)


def small_button(name, kind):
    img = canvas()
    d = ImageDraw.Draw(img)
    m = 6 * S
    d.ellipse((m, m, N - m, N - m), fill=RIM)
    d.ellipse((m + 3 * S, m + 3 * S, N - m - 3 * S, N - m - 3 * S), fill=BODY)
    c = N / 2
    if kind == "menu":
        for dy in (-7, 0, 7):
            d.rounded_rectangle((c - 10 * S, c + (dy - 1.5) * S, c + 10 * S, c + (dy + 1.5) * S), radius=S, fill=LIGHT)
    else:  # view: two overlapping squares
        d.rectangle((c - 10 * S, c - 8 * S, c + 3 * S, c + 4 * S), outline=LIGHT, width=3 * S)
        d.rectangle((c - 3 * S, c - 3 * S, c + 10 * S, c + 9 * S), fill=BODY, outline=LIGHT, width=3 * S)
    save(img, name)


for l in "abxy":
    face(l)
pill("lb", "LB")
pill("rb", "RB")
pill("lt", "LT", True)
pill("rt", "RT", True)
stick("ls", "L")
stick("rs", "R")
stick("l3", "L", True)
stick("r3", "R", True)
for k in ("up", "down", "left", "right"):
    dpad("dpad_" + k, k)
dpad("dpad", None)
small_button("menu", "menu")
small_button("view", "view")
print("pad glyphs written to", OUT)
