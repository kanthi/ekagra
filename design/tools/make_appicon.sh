#!/bin/sh
# Builds Resources/AppIcon.icns from design/icons/glass-light.svg. Dev-only (needs Python + Pillow).
# Colours come from Quick Look's WebKit render (supports SVG filters, but fills the background white);
# the transparent outline comes from AppKit's CoreSVG render. The two are merged with Pillow.
set -e
cd "$(dirname "$0")/../.."
SVG="${1:-design/icons/glass-light.svg}"
TMP="$(mktemp -d)"
qlmanage -t -s 1024 -o "$TMP" "$SVG" >/dev/null 2>&1
swift design/tools/svg2png.swift "$SVG" "$TMP/alpha.png" 1024 2>/dev/null
python3 - "$TMP" "$(basename "$SVG")" <<'PY'
import sys
from PIL import Image
tmp, name = sys.argv[1], sys.argv[2]
col = Image.open(f"{tmp}/{name}.png").convert("RGB").resize((1024, 1024), Image.LANCZOS)
alpha = Image.open(f"{tmp}/alpha.png").convert("RGBA").split()[3]
out = col.copy(); out.putalpha(alpha); out.save(f"{tmp}/icon1024.png")
PY
SET="$TMP/AppIcon.iconset"; mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d "$TMP/icon1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p Resources
iconutil -c icns "$SET" -o Resources/AppIcon.icns
cp "$TMP/icon1024.png" Resources/AppIcon-1024.png
rm -rf "$TMP"
echo "Wrote Resources/AppIcon.icns"
