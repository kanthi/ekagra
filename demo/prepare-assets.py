#!/usr/bin/env python3
"""Crops the VM screenshots into demo/assets/.
   prepare-assets.py <themes-shots-dir> <keys-shots-dir>
The shots come from apple/scripts/tart/themes.sh and apple/build/vm-tools/keys-test.sh (2560x1600, Retina)."""
import sys, os
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
out = os.path.join(here, "assets"); os.makedirs(out, exist_ok=True)
themes, keys = sys.argv[1], sys.argv[2]

def shot(name, d=themes):
    return Image.open(os.path.join(d, name + ".png")).convert("RGB")

def save(img, name, w=None):
    if w: img = img.resize((w, round(img.height * w / img.width)), Image.LANCZOS)
    img.save(os.path.join(out, name + ".jpg"), quality=90)

# Whole screens (shown inside a display frame)
save(shot("dark-aurora-panel"), "screen-panel", 1920)
save(shot("light-forest-break"), "screen-break", 1920)
save(shot("dark-midnight-break"), "screen-break-dark", 1920)
# The panel under its menu-bar item, one per theme (alternating light and dark)
PANEL = (1600, 0, 2440, 1200)
picks = [("dark", "aurora"), ("light", "appleGlass"), ("light", "ink"),
         ("dark", "midnight"), ("light", "forest"), ("dark", "highContrast")]
for mode, th in picks:
    save(shot(f"{mode}-{th}-panel").crop(PANEL), f"panel-{th}", 560)
save(shot("dark-forest-headsup").crop((1760, 40, 2540, 380)), "headsup", 780)
save(shot("light-aurora-menu").crop((1700, 40, 2440, 1010)), "menu", 740)
save(shot("light-aurora-settings").crop((660, 40, 1900, 1460)), "settings-look", 1240)
save(Image.open(os.path.join(keys, "apple-shortcuts.png")).convert("RGB").crop((660, 30, 1700, 800)), "settings-shortcuts", 1040)
print("assets in", out)
