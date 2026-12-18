"""Draws the game's interface art into assets/ui/*.png (original artwork, CC0).

Run with the system python3 (needs Pillow): python3 -I tools/gen_ui_art.py
Everything is drawn at 4x and scaled down for clean anti-aliased outlines.
Frames are 9-slice textures; UIKit sets the margins listed in MARGINS below.

Look: dark slate-blue plates with a brass trim, a crisp black outline on the
outside, a thin light bevel inside, riveted corner brackets and a faint grain.
"""
import json, math, os, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui")
S = 4  # supersampling

INK = (8, 9, 12, 255)
SLATE = (26, 31, 40)
SLATE_HI = (44, 52, 64)
BRASS = (196, 152, 84)
BRASS_HI = (240, 206, 138)
BRASS_LO = (112, 80, 40)
MARGINS = {}


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def grain(img, amount=10, seed=1):
    """Fine noise and a few soft blotches: worn painted metal, not flat colour."""
    rnd = random.Random(seed)
    w, h = img.size
    n = Image.effect_noise((w, h), 40).convert("L")
    blot = Image.effect_noise((max(1, w // 24), max(1, h // 24)), 80).convert("L").resize((w, h), Image.BICUBIC)
    mix = ImageChops.blend(n, blot, 0.55)
    px = img.load()
    m = mix.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            d = int((m[x, y] - 128) / 128 * amount)
            px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), a)
    return img


def vgrad(w, h, top, bottom):
    g = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(g)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return g


def rounded_mask(w, h, r, inset=0):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([inset, inset, w - 1 - inset, h - 1 - inset], r, fill=255)
    return m


def rivet(d, cx, cy, r):
    d.ellipse([cx - r - S, cy - r - S, cx + r + S, cy + r + S], fill=INK)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rgba(BRASS_LO))
    d.ellipse([cx - r * 0.8, cy - r * 0.85, cx + r * 0.5, cy + r * 0.45], fill=rgba(BRASS))
    d.ellipse([cx - r * 0.55, cy - r * 0.6, cx - r * 0.05, cy - r * 0.15], fill=rgba(BRASS_HI))


def frame(name, w, h, margin, fill_top, fill_bot, trim=BRASS, radius=10, outline=3, trim_w=3,
          brackets=True, glow=None, alpha=245, seed=1):
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # soft outer glow (focus / hover states)
    if glow:
        gl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(gl).rounded_rectangle([2 * S, 2 * S, W - 1 - 2 * S, H - 1 - 2 * S], radius * S, outline=rgba(glow, 200), width=5 * S)
        img = Image.alpha_composite(img, gl.filter(ImageFilter.GaussianBlur(3 * S)))
    o = (4 if glow else 1) * S
    d = ImageDraw.Draw(img)
    # black outline
    d.rounded_rectangle([o, o, W - 1 - o, H - 1 - o], radius * S, fill=INK)
    # brass trim band with a top-lit gradient
    t0 = o + outline * S
    trim_img = vgrad(W, H, tuple(min(255, c + 40) for c in trim), tuple(int(c * 0.55) for c in trim))
    tm = rounded_mask(W, H, (radius - outline) * S, t0)
    img.paste(trim_img, (0, 0), tm)
    # inner dark line, then the plate
    i0 = t0 + trim_w * S
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([i0, i0, W - 1 - i0, H - 1 - i0], max(1, radius - outline - trim_w) * S, fill=INK)
    p0 = i0 + S
    plate = vgrad(W, H, fill_top, fill_bot)
    plate.putalpha(255)
    plate = grain(plate, 9, seed)
    pm = rounded_mask(W, H, max(1, radius - outline - trim_w - 1) * S, p0)
    img.paste(plate, (0, 0), pm)
    # light bevel on the plate's top edge, shade at the bottom
    d = ImageDraw.Draw(img)
    d.line([(p0 + radius * S, p0 + S), (W - p0 - radius * S, p0 + S)], fill=(255, 255, 255, 38), width=S)
    d.line([(p0 + radius * S, H - p0 - 2 * S), (W - p0 - radius * S, H - p0 - 2 * S)], fill=(0, 0, 0, 90), width=2 * S)
    if brackets:
        L = min(margin - 2, 18) * S
        for (cx, cy, sx, sy) in [(o, o, 1, 1), (W - 1 - o, o, -1, 1), (o, H - 1 - o, 1, -1), (W - 1 - o, H - 1 - o, -1, -1)]:
            # L-shaped corner bracket with outline, then a rivet
            pts = [(cx, cy), (cx + sx * L, cy), (cx + sx * L, cy + sy * 5 * S), (cx + sx * 5 * S, cy + sy * 5 * S),
                   (cx + sx * 5 * S, cy + sy * L), (cx, cy + sy * L)]
            d.polygon(pts, fill=INK)
            inner = [(cx + sx * S, cy + sy * S), (cx + sx * (L - S), cy + sy * S), (cx + sx * (L - S), cy + sy * 4 * S),
                     (cx + sx * 4 * S, cy + sy * 4 * S), (cx + sx * 4 * S, cy + sy * (L - S)), (cx + sx * S, cy + sy * (L - S))]
            d.polygon(inner, fill=rgba(BRASS_HI if glow else BRASS))
            rivet(d, cx + sx * 9 * S, cy + sy * 9 * S, 2.2 * S)
    if alpha < 255:
        a = img.getchannel("A").point(lambda v: int(v * alpha / 255))
        img.putalpha(a)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"))
    MARGINS[name] = margin


def bar_parts():
    """Bar frame (outline + recess), a fill strip (grayscale, tinted in game) and a glass overlay."""
    w, h, m = 96, 32, 14
    W, H = w * S, h * S
    # frame: outline, brass rim, dark recess
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = H // 2
    d.rounded_rectangle([0, 0, W - 1, H - 1], r, fill=INK)
    rim = vgrad(W, H, BRASS_HI, BRASS_LO)
    img.paste(rim, (0, 0), rounded_mask(W, H, r - 2 * S, 2 * S))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([5 * S, 5 * S, W - 1 - 5 * S, H - 1 - 5 * S], r - 5 * S, fill=INK)
    rec = vgrad(W, H, (10, 11, 14), (30, 33, 40))
    img.paste(rec, (0, 0), rounded_mask(W, H, r - 6 * S, 6 * S))
    img.resize((w, h), Image.LANCZOS).save(os.path.join(OUT, "bar_frame.png"))
    MARGINS["bar_frame"] = m
    # fill: light at top, darker below, a bright line along the top, faint grain
    fw, fh = 64, 20
    W, H = fw * S, fh * S
    f = vgrad(W, H, (255, 255, 255), (150, 150, 150))
    f = grain(f, 8, 7)
    d = ImageDraw.Draw(f)
    d.line([(0, int(H * 0.22)), (W, int(H * 0.22))], fill=(255, 255, 255, 255), width=2 * S)
    d.line([(0, H - S), (W, H - S)], fill=(70, 70, 70, 255), width=2 * S)
    mask = rounded_mask(W, H, H // 2, 0)
    f.putalpha(mask)
    f.resize((fw, fh), Image.LANCZOS).save(os.path.join(OUT, "bar_fill.png"))
    MARGINS["bar_fill"] = 10
    # glass overlay: soft highlight on the upper half and segment notches
    w2, h2 = 96, 32
    W, H = w2 * S, h2 * S
    g = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(g)
    d.rounded_rectangle([7 * S, 7 * S, W - 7 * S, int(H * 0.45)], 6 * S, fill=(255, 255, 255, 34))
    g.resize((w2, h2), Image.LANCZOS).save(os.path.join(OUT, "bar_glass.png"))
    MARGINS["bar_glass"] = 14


def ring(name, size, inner_frac, ticks=True, letters=False):
    """Round frame for the minimap and portraits: outline, brass ring, compass ticks."""
    W = size * S
    c = W / 2
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    R = c - 2 * S
    d.ellipse([c - R, c - R, c + R, c + R], fill=INK)
    rim = vgrad(W, W, BRASS_HI, BRASS_LO)
    m = Image.new("L", (W, W), 0)
    md = ImageDraw.Draw(m)
    R2 = R - 3 * S
    Ri = R * inner_frac
    md.ellipse([c - R2, c - R2, c + R2, c + R2], fill=255)
    md.ellipse([c - Ri - 2 * S, c - Ri - 2 * S, c + Ri + 2 * S, c + Ri + 2 * S], fill=0)
    img.paste(grain(rim, 10, 3), (0, 0), m)
    d = ImageDraw.Draw(img)
    # inner black lip, a see-through hole, and a shadow cast onto the map
    d.ellipse([c - Ri - 2 * S, c - Ri - 2 * S, c + Ri + 2 * S, c + Ri + 2 * S], outline=INK, width=3 * S)
    cut = Image.new("L", (W, W), 255)
    ImageDraw.Draw(cut).ellipse([c - Ri + S, c - Ri + S, c + Ri - S, c + Ri - S], fill=0)
    img.putalpha(ImageChops.multiply(img.getchannel("A"), cut))
    sh = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([c - Ri, c - Ri, c + Ri, c + Ri], outline=(0, 0, 0, 170), width=9 * S)
    sh = sh.filter(ImageFilter.GaussianBlur(5 * S))
    hole = Image.new("L", (W, W), 0)
    ImageDraw.Draw(hole).ellipse([c - Ri, c - Ri, c + Ri, c + Ri], fill=255)
    sh.putalpha(ImageChops.multiply(sh.getchannel("A"), hole))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)
    # groove line through the middle of the ring
    Rm = (R2 + Ri) / 2
    d.ellipse([c - Rm, c - Rm, c + Rm, c + Rm], outline=rgba(BRASS_LO, 200), width=S)
    if ticks:
        for i in range(36):
            a = i / 36 * math.tau
            l = (R2 - Ri) * (0.55 if i % 9 == 0 else 0.25)
            x0, y0 = c + math.sin(a) * (R2 - 1.5 * S), c - math.cos(a) * (R2 - 1.5 * S)
            x1, y1 = c + math.sin(a) * (R2 - l), c - math.cos(a) * (R2 - l)
            d.line([(x0, y0), (x1, y1)], fill=INK, width=int(1.6 * S) if i % 9 == 0 else S)
    for i in range(4):
        a = i / 4 * math.tau + math.tau / 8
        rivet(d, c + math.sin(a) * (R2 + Ri) / 2, c - math.cos(a) * (R2 + Ri) / 2, 2.4 * S)
    img.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def disc(name, size, col_in, col_out):
    W = size * S
    c = W / 2
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    for i in range(60):
        t = i / 59
        r = c * (1 - t)
        col = tuple(int(col_out[k] + (col_in[k] - col_out[k]) * t) for k in range(3))
        ImageDraw.Draw(img).ellipse([c - r, c - r, c + r, c + r], fill=col + (255,))
    img = grain(img, 7, 9)
    img.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def diamond(d, cx, cy, rx, ry, fill, hi=None):
    """A small brass lozenge with a black outline (scroll bar finials)."""
    d.polygon([(cx, cy - ry - S), (cx + rx + S, cy), (cx, cy + ry + S), (cx - rx - S, cy)], fill=INK)
    d.polygon([(cx, cy - ry), (cx + rx, cy), (cx, cy + ry), (cx - rx, cy)], fill=rgba(fill))
    if hi:
        d.polygon([(cx, cy - ry * 0.7), (cx - rx * 0.6, cy), (cx, cy + ry * 0.1)], fill=rgba(hi))


def scroll_parts():
    """Thin ornate scroll bar: a narrow recessed slot with brass rails and a
    lozenge finial at each end, and a turned-brass thumb with pointed caps and
    a knurled middle (the middle tiles, so the knurl keeps its pitch)."""
    # track: 16 x 64, 9-slice margins 7 (sides) / 12 (ends)
    w, h = 16, 64
    W, H = w * S, h * S
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = W / 2
    top, bot = 9 * S, H - 9 * S
    # outline, brass rails, dark recess
    d.rounded_rectangle([cx - 4 * S, top, cx + 4 * S, bot], 3 * S, fill=INK)
    rails = vgrad(W, H, BRASS, BRASS_LO)
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([cx - 3 * S, top + S, cx + 3 * S, bot - S], 2 * S, fill=255)
    img.paste(rails, (0, 0), m)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([cx - 2 * S, top + 2 * S, cx + 2 * S, bot - 2 * S], S, fill=(14, 16, 20, 255))
    d.line([(cx - 1.4 * S, top + 3 * S), (cx - 1.4 * S, bot - 3 * S)], fill=(0, 0, 0, 160), width=S)
    # finials
    diamond(d, cx, 5 * S, 3.2 * S, 4 * S, BRASS, BRASS_HI)
    diamond(d, cx, H - 5 * S, 3.2 * S, 4 * S, BRASS, BRASS_HI)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(os.path.join(OUT, "scroll_track.png"))
    MARGINS["scroll_track"] = [7, 12]

    # thumb: 16 x 48, margins 7 (sides) / 10 (ends); middle 28 px tiles with a 4 px knurl
    def thumb(name, hi_boost):
        w, h = 16, 48
        W, H = w * S, h * S
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        if hi_boost:
            gl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(gl).rounded_rectangle([2 * S, 3 * S, W - 2 * S, H - 3 * S], 4 * S, fill=(255, 196, 92, 150))
            img = Image.alpha_composite(img, gl.filter(ImageFilter.GaussianBlur(2 * S)))
        cx = W / 2
        hw = 4.5 * S
        # pointed caps + body outline
        out = [(cx, 0.5 * S), (cx + hw + S, 7 * S), (cx + hw + S, H - 7 * S), (cx, H - 0.5 * S), (cx - hw - S, H - 7 * S), (cx - hw - S, 7 * S)]
        ImageDraw.Draw(img).polygon(out, fill=INK)
        # turned brass: light on the left, dark on the right
        body = Image.new("RGBA", (W, H))
        bd = ImageDraw.Draw(body)
        lo = BRASS_LO
        hi = tuple(min(255, c + 30) for c in BRASS_HI) if hi_boost else BRASS_HI
        mid = tuple(min(255, c + 24) for c in BRASS) if hi_boost else BRASS
        for x in range(W):
            t = (x - (cx - hw)) / (2 * hw)
            t = max(0.0, min(1.0, t))
            if t < 0.3:
                c = tuple(int(mid[i] + (hi[i] - mid[i]) * (t / 0.3)) for i in range(3))
            else:
                c = tuple(int(hi[i] + (lo[i] - hi[i]) * ((t - 0.3) / 0.7)) for i in range(3))
            bd.line([(x, 0), (x, H)], fill=c + (255,))
        inner = [(cx, 2 * S), (cx + hw, 7.5 * S), (cx + hw, H - 7.5 * S), (cx, H - 2 * S), (cx - hw, H - 7.5 * S), (cx - hw, 7.5 * S)]
        m = Image.new("L", (W, H), 0)
        ImageDraw.Draw(m).polygon(inner, fill=255)
        img.paste(body, (0, 0), m)
        d = ImageDraw.Draw(img)
        # collars where the caps meet the body
        for y in (10 * S, H - 10 * S):
            d.line([(cx - hw, y), (cx + hw, y)], fill=INK, width=S)
        # knurl: a dark and a light line every 4 px through the tiled middle
        for k in range(7):
            y = 10 * S + (k * 4 + 2) * S
            d.line([(cx - hw + S, y), (cx + hw - S, y)], fill=(60, 40, 18, 150), width=S)
            d.line([(cx - hw + S, y + S), (cx + hw - S, y + S)], fill=(255, 236, 190, 90), width=S)
        img = img.resize((w, h), Image.LANCZOS)
        img.save(os.path.join(OUT, name + ".png"))
        MARGINS[name] = [7, 10]

    thumb("scroll_thumb", False)
    thumb("scroll_thumb_hi", True)


def main():
    os.makedirs(OUT, exist_ok=True)
    random.seed(4)
    if "scroll" in sys.argv[1:]:
        # only the scroll bar parts (leaves every other picture as it is)
        scroll_parts()
        print("scroll bar art written")
        return
    scroll_parts()
    # panels: big menu windows and small HUD plates
    frame("panel", 128, 128, 34, SLATE_HI, SLATE, radius=12, seed=2)
    frame("plate", 64, 64, 18, (36, 42, 52), (22, 26, 33), radius=8, outline=2, trim_w=2, brackets=False, alpha=225, seed=3)
    frame("row", 64, 48, 14, (32, 37, 46), (24, 28, 35), trim=(78, 84, 96), radius=6, outline=2, trim_w=1, brackets=False, seed=5)
    # buttons
    frame("btn", 96, 48, 16, (54, 62, 76), (32, 37, 46), radius=8, outline=2, trim_w=2, brackets=False, seed=6)
    frame("btn_hover", 96, 48, 16, (74, 84, 100), (44, 50, 62), trim=BRASS_HI, radius=8, outline=2, trim_w=2, brackets=False, seed=6)
    frame("btn_focus", 104, 56, 20, (82, 70, 48), (52, 42, 28), trim=BRASS_HI, radius=10, outline=2, trim_w=2, brackets=False, glow=(255, 196, 92), seed=6)
    frame("btn_pressed", 96, 48, 16, (30, 34, 42), (48, 54, 66), trim=BRASS, radius=8, outline=2, trim_w=2, brackets=False, seed=6)
    frame("btn_disabled", 96, 48, 16, (34, 36, 40), (28, 30, 34), trim=(70, 72, 78), radius=8, outline=2, trim_w=2, brackets=False, alpha=200, seed=6)
    # tabs
    frame("tab_on", 96, 48, 16, (86, 72, 46), (60, 48, 30), trim=BRASS_HI, radius=8, outline=2, trim_w=2, brackets=False, seed=8)
    frame("tab_off", 96, 48, 16, (40, 46, 56), (28, 32, 40), trim=(90, 94, 104), radius=8, outline=2, trim_w=2, brackets=False, seed=8)
    bar_parts()
    ring("minimap_ring", 256, 0.84)
    ring("portrait_ring", 160, 0.86, ticks=False)
    ring("icon_ring", 64, 0.8, ticks=False)
    disc("minimap_disc", 256, (46, 58, 54), (18, 22, 24))
    disc("icon_disc", 64, (52, 60, 72), (20, 24, 30))
    with open(os.path.join(OUT, "margins.json"), "w") as fh:
        json.dump(MARGINS, fh, indent=1, sort_keys=True)
    print("ui art written:", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
