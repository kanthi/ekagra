#!/usr/bin/env python3
"""Crops VM screenshots (from apple/scripts/tart/themes.sh) into the README images here.
   make.py <shots-dir> [<shots-dir> ...]   later folders win when a file is in more than one."""
import sys, os
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
src = {}
for d in sys.argv[1:]:
    for f in os.listdir(d):
        if f.endswith(".png"): src[f[:-4]] = os.path.join(d, f)

def shot(name):
    return Image.open(src[name]).convert("RGB")

def crop(img, box):  # box in 1600x1000 screen points, scaled to the shot's size
    s = img.width / 1600
    return img.crop(tuple(round(v * s) for v in box))

def save(img, name, w):
    img = img.resize((w, round(img.height * w / img.width)), Image.LANCZOS)
    img.save(os.path.join(here, name + ".jpg"), quality=86, optimize=True)

BOX = {"panel": (1150, 25, 1510, 560), "menu": (1170, 25, 1495, 530), "settings": (490, 40, 1110, 900),
       "history": (490, 80, 1110, 750), "headsup": (1200, 28, 1600, 190), "break": (500, 180, 1100, 820)}
W = {"panel": 540, "menu": 488, "settings": 620, "history": 620, "headsup": 600, "break": 600}
for mode in ("light", "dark"):
    for s, box in BOX.items():
        save(crop(shot(f"{mode}-porcelain-{s}"), box), f"porcelain-{mode}-{s}", W[s])
    save(shot(f"{mode}-porcelain-break"), f"porcelain-{mode}-break-screen", 1280)

# every theme's panel, one strip per mode
themes = ["aurora", "appleGlass", "ink", "midnight", "forest", "porcelain", "highContrast"]
for mode in ("light", "dark"):
    tiles = [crop(shot(f"{mode}-{t}-panel"), BOX["panel"]).resize((360, 535), Image.LANCZOS) for t in themes]
    strip = Image.new("RGB", (len(tiles) * 370 - 10, 535), (255, 255, 255) if mode == "light" else (20, 22, 26))
    for i, im in enumerate(tiles): strip.paste(im, (i * 370, 0))
    save(strip, f"themes-{mode}", 1800)
print("written to", here)
