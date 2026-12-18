"""Rasterises the game-icons.net icons the game uses into assets/icons/<name>.png.

Icons by Lorc, Delapouite, Skoll, Sbed, Carl Olsen and Zeromancer from
https://game-icons.net, CC BY 3.0 (credited in CREDITS.md). Source SVGs live in
raw_assets/game-icons (gitignored). Each icon is drawn white with a dark
outline and soft shadow, so it reads on any background and can be tinted.
Needs inkscape and Pillow:  python3 -I tools/install_icons.py
"""
import os, subprocess, sys, tempfile
from PIL import Image, ImageFilter, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "raw_assets", "game-icons")
OUT = os.path.join(ROOT, "assets", "icons")
SIZE = 128
# game name -> author/icon
ICONS = {
    # resources
    "wood": "delapouite/log", "scrap": "lorc/metal-bar", "cloth": "delapouite/rolled-cloth",
    "parts": "lorc/gears", "fuel": "delapouite/jerrycan", "seeds": "delapouite/seedling",
    "firewood": "delapouite/wood-pile",
    # food and drink
    "canned_beans": "delapouite/canned-fish", "preserved_jar": "delapouite/honey-jar",
    "fresh_produce": "delapouite/carrot", "raw_meat": "lorc/meat", "jerky": "delapouite/steak",
    "bottled_water": "delapouite/water-bottle", "well_water": "sbed/water-drop", "whiskey": "delapouite/brandy-bottle",
    # medicine
    "bandage": "lorc/bandage-roll", "medkit": "delapouite/first-aid-kit", "antibiotics": "lorc/pill",
    # ammunition
    "pistol_ammo": "lorc/bullets", "rifle_ammo": "sbed/ammo-box", "shells": "delapouite/shotgun-rounds",
    "bolts": "lorc/arrow-cluster", "old_photo": "delapouite/photo-camera",
    # status and HUD
    "health": "zeromancer/heart-plus", "stamina": "delapouite/running-shoe", "hunger": "lorc/knife-fork",
    "thirst": "sbed/water-drop", "tired": "delapouite/night-sleep", "cold": "lorc/snowflake-1",
    "sun": "lorc/sun", "moon": "lorc/moon", "defense": "delapouite/stone-wall", "beds": "delapouite/bed",
    "survivor": "delapouite/person", "food": "delapouite/meal", "water": "sbed/water-drop",
    "pack": "delapouite/backpack", "build": "lorc/hammer-nails", "time": "lorc/hourglass", "weight": "delapouite/weight",
    "journal": "delapouite/book-cover", "menu": "lorc/cog", "flashlight": "delapouite/flashlight",
    "area_map": "lorc/treasure-map", "fists": "skoll/fist", "kitchen_knife": "lorc/kitchen-knives",
    "machete": "lorc/machete", "baseball_bat": "delapouite/baseball-bat", "lead_pipe": "delapouite/lead-pipe",
    "wood_axe": "lorc/wood-axe", "pitchfork": "delapouite/pitchfork", "revolver": "skoll/revolver",
    "hunting_rifle": "skoll/winchester-rifle", "shotgun": "sbed/shotgun", "crossbow": "carl-olsen/crossbow",
    "map": "lorc/compass", "craft": "lorc/anvil", "medicine": "sbed/medical-pack", "ammo": "lorc/bullets",
    # craftable backpacks
    "sturdy_pack": "lorc/knapsack", "hiking_pack": "delapouite/light-backpack", "frame_pack": "delapouite/backpack",
}


def find(rel):
    p = os.path.join(SRC, rel + ".svg")
    if os.path.exists(p):
        return p
    name = rel.split("/")[-1] + ".svg"
    for d in os.listdir(SRC):
        q = os.path.join(SRC, d, name)
        if os.path.exists(q):
            return q
    raise SystemExit("missing icon " + rel)


def main():
    # optional names on the command line: only (re)draw those icons
    only = set(sys.argv[1:])
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name, rel in ICONS.items():
            if only and name not in only:
                continue
            raw = os.path.join(tmp, name + ".png")
            inner = int(SIZE * 0.84)
            subprocess.run(["inkscape", find(rel), "--export-type=png", f"--export-filename={raw}",
                            f"--export-width={inner}", f"--export-height={inner}"], check=True, capture_output=True)
            ic = Image.open(raw).convert("RGBA")
            canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            off = (SIZE - inner) // 2
            a = Image.new("L", (SIZE, SIZE), 0)
            a.paste(ic.getchannel("A"), (off, off))
            # outline: dilated alpha in near-black, then a soft drop shadow
            outline = a.filter(ImageFilter.MaxFilter(7))
            shadow = outline.filter(ImageFilter.GaussianBlur(3))
            sh = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            sh.putalpha(shadow.point(lambda v: int(v * 0.7)))
            canvas = Image.alpha_composite(canvas, ImageChops.offset(sh, 2, 3))
            ol = Image.new("RGBA", (SIZE, SIZE), (10, 10, 14, 0))
            ol.putalpha(outline)
            canvas = Image.alpha_composite(canvas, ol)
            white = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
            white.putalpha(a)
            canvas = Image.alpha_composite(canvas, white)
            canvas.save(os.path.join(OUT, name + ".png"))
    print(len(ICONS), "icons written")


if __name__ == "__main__":
    main()
