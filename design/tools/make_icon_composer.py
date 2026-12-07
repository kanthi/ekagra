#!/usr/bin/env python3
"""Build Ekagra's Icon Composer (.icon) app icon and the alternative icon options.

Run from the repo root:  python3 design/tools/make_icon_composer.py [--render]

Writes
  apple/Resources/AppIcon.icon/       the shipping icon: icon.json + Assets/ (SVG layers, haze PNGs)
  design/icon-options/<slug>.icon/    alternative directions, same format
With --render (needs Xcode 26+ for ictool) it also renders every appearance with Apple's own renderer:
  design/icons/appicon-appearances.png   the shipping icon in all six appearances
  design/icon-options/options-sheet.png  every option in Default / Dark / Tinted dark / Clear light

Layout rules (Apple HIG, App icons + "Creating your app icon using Icon Composer"):
  - 1024 x 1024 px square canvas for macOS, unmasked. The system applies the rounded-rect mask, so no
    squircle, drop shadow or margin is drawn here (the old SVGs in design/icons/ had an 824 px body).
  - Flat foreground shapes with clear edges; no baked blur, shadow, specular or glow. Liquid Glass
    (specular, refraction, translucency, shadow) is set per group in icon.json.
  - At most four groups. Background is the document fill (solid or gradient), not an image.
  - Appearances: default, dark, and mono (clear light/dark, tinted light/dark come from mono).
    In icon.json the overrides are "*-specializations" entries keyed "appearance": "dark" | "tinted".
Needs Pillow only for the soft haze PNG of the shipping icon.
"""
import json
import math
import os
import shutil
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
APPICON = os.path.join(ROOT, "apple", "Resources", "AppIcon.icon")
OPTIONS = os.path.join(ROOT, "design", "icon-options")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"

C = 512
K = 1024 / 824  # the old studies drew on an 824 px squircle body; scale their geometry to the full canvas

CORAL_HI, CORAL, CORAL_LO = "#F59E8E", "#E87461", "#D45744"
NAVY = "#24303C"


# ------------------------------------------------------------------ helpers
def polar(cx, cy, r, deg):
    """deg clockwise from 12 o'clock."""
    t = math.radians(deg - 90)
    return cx + r * math.cos(t), cy + r * math.sin(t)


def arc(cx, cy, r, a0, a1):
    x0, y0 = polar(cx, cy, r, a0)
    x1, y1 = polar(cx, cy, r, a1)
    large = 1 if (a1 - a0) % 360 > 180 else 0
    return f"M{x0:.2f},{y0:.2f} A{r:.2f},{r:.2f} 0 {large} 1 {x1:.2f},{y1:.2f}"


def band(cx, cy, r, w, a0, a1):
    """A stroked arc with round caps as a filled outline. Liquid Glass reads a layer's filled shape, and
    an open stroked path gets a specular edge along its chord in the flat (pre-26) renders."""
    ro, ri, h = r + w / 2, r - w / 2, w / 2
    large = 1 if (a1 - a0) % 360 > 180 else 0
    (ox0, oy0), (ox1, oy1) = polar(cx, cy, ro, a0), polar(cx, cy, ro, a1)
    (ix0, iy0), (ix1, iy1) = polar(cx, cy, ri, a0), polar(cx, cy, ri, a1)
    return (f"M{ox0:.2f},{oy0:.2f} A{ro:.2f},{ro:.2f} 0 {large} 1 {ox1:.2f},{oy1:.2f} "
            f"A{h:.2f},{h:.2f} 0 0 1 {ix1:.2f},{iy1:.2f} A{ri:.2f},{ri:.2f} 0 {large} 0 {ix0:.2f},{iy0:.2f} "
            f"A{h:.2f},{h:.2f} 0 0 1 {ox0:.2f},{oy0:.2f} Z")


def ring(cx, cy, r, w, fill):
    """A full ring as an even-odd filled path (see band())."""
    ro, ri = r + w / 2, r - w / 2
    circ = lambda rr: f"M{cx - rr:.2f},{cy:.2f} a{rr:.2f},{rr:.2f} 0 1 0 {2 * rr:.2f},0 a{rr:.2f},{rr:.2f} 0 1 0 {-2 * rr:.2f},0 Z"
    return f'<path d="{circ(ro)} {circ(ri)}" fill-rule="evenodd" fill="{fill}"/>'


def svg(inner, defs=""):
    d = f"<defs>{defs}</defs>" if defs else ""
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
        f"{d}{inner}</svg>\n"
    )


def col(hex_, a=1.0, space="srgb"):
    h = hex_.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))
    return f"{space}:{r:.5f},{g:.5f},{b:.5f},{a:.5f}"


WHITE = {"solid": "srgb:1.00000,1.00000,1.00000,1.00000"}


def gradient(c0, c1, y0=0.0, y1=1.0, x0=0.5, x1=0.5):
    return {"linear-gradient": [col(c0), col(c1)], "orientation": {"start": {"x": x0, "y": y0}, "stop": {"x": x1, "y": y1}}}


def spec(default, dark=None, tinted=None):
    """A *-specializations list: default value plus optional dark / tinted (mono) overrides."""
    out = [{"value": default}]
    if dark is not None:
        out.append({"appearance": "dark", "value": dark})
    if tinted is not None:
        out.append({"appearance": "tinted", "value": tinted})
    return out


def layer(name, image, glass=True, opacity=None, fill=None, hidden=None, image_dark=None, blend=None):
    """opacity / fill / hidden: a plain value or a (default, dark, tinted) tuple."""
    lay = {"image-name": image, "name": name}
    if image_dark:
        lay["image-name-specializations"] = spec(image, image_dark)
        del lay["image-name"]
    lay["glass"] = glass
    for key, val in (("opacity", opacity), ("fill", fill), ("hidden", hidden)):
        if val is None:
            continue
        if isinstance(val, tuple):
            lay[f"{key}-specializations"] = spec(*val)
        else:
            lay[key] = val
    if blend:
        lay["blend-mode"] = blend
    return lay


def group(name, layers, shadow=("neutral", 0.5), translucency=0.5, specular=True, lighting=None, blur=None, hidden=None):
    g = {"name": name, "layers": layers, "shadow": {"kind": shadow[0], "opacity": shadow[1]},
         "translucency": {"enabled": translucency is not None, "value": translucency or 0}, "specular": specular}
    if lighting:
        g["lighting"] = lighting
    if blur is not None:
        g["blur-material"] = blur
    if hidden is not None:
        g["hidden-specializations"] = spec(*hidden)
    return g


def write_icon(path, fill, groups, assets):
    """fill: (default, dark, tinted) document fill; groups: front-to-back; assets: {filename: svg text | bytes}."""
    if os.path.isdir(path):
        shutil.rmtree(path)
    os.makedirs(os.path.join(path, "Assets"))
    for name, data in assets.items():
        mode = "wb" if isinstance(data, bytes) else "w"
        with open(os.path.join(path, "Assets", name), mode) as fh:
            fh.write(data)
    doc = {"fill-specializations": spec(*fill), "groups": groups, "supported-platforms": {"squares": ["macOS"]}}
    with open(os.path.join(path, "icon.json"), "w") as fh:
        json.dump(doc, fh, indent=2)
        fh.write("\n")


# ------------------------------------------------------- shipping icon: glass dial
def haze_png(dark):
    """Soft pastel tomato and pastel green Aura mist behind the dial (zero violet). Glass off."""
    from io import BytesIO
    from PIL import Image, ImageDraw, ImageFilter

    blobs = [
        ((240, 235), 295, "#E87461" if dark else "#F59E8E", 0.62 if dark else 0.78),
        ((390, 290), 210, "#F59E8E" if dark else "#FBBFB3", 0.30 if dark else 0.44),
        ((785, 785), 310, "#4EB987" if dark else "#82DBB2", 0.60 if dark else 0.76),
        ((650, 725), 215, "#82DBB2" if dark else "#B4EED3", 0.28 if dark else 0.42),
    ]
    out = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    for (x, y), r, hex_, op in blobs:
        x, y, r = (x - C) * K + C, (y - C) * K + C, r * K
        h = hex_.lstrip("#")
        rgb = tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))
        blob = Image.new("RGBA", (1024, 1024), rgb + (0,))
        draw = ImageDraw.Draw(blob)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=rgb + (int(255 * op * 0.50),))
        draw.ellipse((x - r * 0.60, y - r * 0.60, x + r * 0.60, y + r * 0.60), fill=rgb + (int(255 * op),))
        out = Image.alpha_composite(out, blob.filter(ImageFilter.GaussianBlur(110 * K)))
    buf = BytesIO()
    out.save(buf, "PNG", optimize=True)
    return buf.getvalue()


def appicon():
    R_DIAL, R_GROOVE, W_GROOVE, W_ARC, R_KNOB = 302 * K, 200 * K, 54 * K, 40 * K, 98 * K
    ticks = []
    for i in range(60):
        deg = 6 * i
        if i % 15 == 0:
            r0, r1, w, op = 274, 248, 8.5, 0.94
        elif i % 5 == 0:
            r0, r1, w, op = 272, 256, 5.5, 0.60
        else:
            r0, r1, w, op = 270, 262, 2.6, 0.28
        x0, y0 = polar(C, C, r0 * K, deg)
        x1, y1 = polar(C, C, r1 * K, deg)
        ticks.append(f'<line x1="{x0:.1f}" y1="{y0:.1f}" x2="{x1:.1f}" y2="{y1:.1f}" stroke="{NAVY}" '
                     f'stroke-width="{w * K:.1f}" stroke-linecap="round" opacity="{op}"/>')

    tip_x, tip_y = polar(C, C, R_GROOVE, 250)
    assets = {
        "haze-light.png": haze_png(False),
        "haze-dark.png": haze_png(True),
        "1-dial.svg": svg(f'<circle cx="{C}" cy="{C}" r="{R_DIAL:.1f}" fill="#FFFFFF"/>'),
        "1b-bevel.svg": svg(ring(C, C, R_DIAL - 7 * K, 5 * K, "#FFFFFF")),
        "2-ticks.svg": svg("".join(ticks)),
        "3-groove.svg": svg(ring(C, C, R_GROOVE, W_GROOVE, NAVY)),
        "4-arc.svg": svg(
            f'<path d="{band(C, C, R_GROOVE, W_ARC, 0, 250)}" fill="url(#a)"/>',
            f'<linearGradient id="a" x1="0" y1="0" x2="1" y2="1">'
            f'<stop offset="0" stop-color="{CORAL_HI}"/>'
            f'<stop offset="0.52" stop-color="{CORAL}"/>'
            f'<stop offset="1" stop-color="{CORAL_LO}"/></linearGradient>'),
        "4b-arc-glint.svg": svg(
            f'<path d="{band(C, C, R_GROOVE + 7.5 * K, 6.5 * K, 14, 112)}" fill="url(#g1)"/>'
            f'<circle cx="{tip_x:.1f}" cy="{tip_y:.1f}" r="{9.5 * K:.1f}" fill="#FFFFFF" opacity="0.92"/>',
            '<linearGradient id="g1" x1="0" y1="0" x2="1" y2="1">'
            '<stop offset="0" stop-color="#FFFFFF" stop-opacity="0.72"/>'
            '<stop offset="1" stop-color="#FFFFFF" stop-opacity="0.10"/></linearGradient>'),
        "5-knob.svg": svg(f'<circle cx="{C}" cy="{C}" r="{R_KNOB:.1f}" fill="#FFFFFF"/>'),
        "5b-knob-glint.svg": svg(f'<path d="{band(C, C, R_KNOB - 8 * K, 4.5 * K, -70, 20)}" fill="url(#g2)"/>',
                                 '<linearGradient id="g2" x1="0" y1="0" x2="1" y2="1">'
                                 '<stop offset="0" stop-color="#FFFFFF" stop-opacity="0.78"/>'
                                 '<stop offset="1" stop-color="#FFFFFF" stop-opacity="0.08"/></linearGradient>'),
        "6-pointer.svg": svg(f'<rect x="{C - 7 * K:.1f}" y="{C - 52 * K:.1f}" width="{14 * K:.1f}" height="{104 * K:.1f}" rx="{7 * K:.1f}" fill="{CORAL}"/>'),
    }
    white = {"solid": col("#FFFFFF")}
    groups = [  # front to back
        group("Knob", [
            layer("Pointer", "6-pointer.svg", glass=False, fill=({"automatic-gradient": col(CORAL)}, None, white)),
            layer("Knob Glint", "5b-knob-glint.svg", glass=False, opacity=(0.62, 0.34, 0.3)),
            layer("Knob", "5-knob.svg", opacity=(0.78, 0.24, 0.5)),
        ], shadow=("neutral", 0.48)),
        group("Arc", [
            layer("Arc Glint", "4b-arc-glint.svg", glass=False, opacity=(0.68, 0.52, 0.4)),
            layer("Arc", "4-arc.svg", fill=("automatic", None, white)),
        ], shadow=("layer-color", 0.52), translucency=None),
        group("Dial", [
            layer("Groove", "3-groove.svg", glass=False, opacity=(0.11, 0.46, 0.25),
                  fill=("automatic", {"solid": col("#000000")}, None)),
            layer("Ticks", "2-ticks.svg", glass=False, opacity=(0.56, 0.68, 0.64), fill=("automatic", white, white)),
            layer("Bevel", "1b-bevel.svg", glass=False, opacity=(0.55, 0.16, 0.25)),
            layer("Dial", "1-dial.svg", opacity=(0.58, 0.14, 0.3)),
        ], shadow=("neutral", 0.38), translucency=0.6, lighting="combined"),
        group("Haze", [
            layer("Haze", "haze-light.png", glass=False, image_dark="haze-dark.png", hidden=(False, None, True)),
        ], shadow=("none", 0), translucency=None, specular=False),
    ]
    fill = (gradient("#FCFBFD", "#E6ECF2"), gradient("#1E2430", "#0C1018"), None)
    write_icon(APPICON, fill, groups, assets)


# ------------------------------------------------------------ new directions
def opt_bindu():
    """Bindu: one point. Three glass rings close in on a single coral dot (ekagrata, one-pointedness)."""
    assets = {
        "1-ring-outer.svg": svg(ring(C, C, 360, 56, "#FFFFFF")),
        "2-ring-mid.svg": svg(ring(C, C, 250, 56, "#FFFFFF")),
        "3-ring-inner.svg": svg(ring(C, C, 148, 56, "#FFFFFF")),
        "4-bindu.svg": svg(f'<circle cx="{C}" cy="{C}" r="70" fill="{CORAL}"/>'),
    }
    groups = [
        group("Bindu", [layer("Bindu", "4-bindu.svg", fill=("automatic", None, WHITE))], shadow=("layer-color", 0.6)),
        group("Rings", [
            layer("Inner", "3-ring-inner.svg", opacity=0.85),
            layer("Middle", "2-ring-mid.svg", opacity=0.55),
            layer("Outer", "1-ring-outer.svg", opacity=0.3),
        ], translucency=0.5),
    ]
    return (gradient("#3B4A7A", "#1A2142"), gradient("#1E2438", "#0A0D18"), None), groups, assets


def opt_diya():
    """Diya: the steady flame of a lamp out of the wind, the classic image of a settled mind."""
    flame = (f"M{C},170 C{C + 40},300 {C + 170},380 {C + 150},540 C{C + 135},650 {C + 70},700 {C},700 "
             f"C{C - 70},700 {C - 135},650 {C - 150},540 C{C - 170},380 {C - 40},300 {C},170 Z")
    core = (f"M{C},380 C{C + 25},450 {C + 85},500 {C + 75},585 C{C + 68},640 {C + 35},665 {C},665 "
            f"C{C - 35},665 {C - 68},640 {C - 75},585 C{C - 85},500 {C - 25},450 {C},380 Z")
    bowl = f"M{C - 290},720 H{C + 290} C{C + 270},850 {C + 150},900 {C},900 C{C - 150},900 {C - 270},850 {C - 290},720 Z"
    assets = {
        "1-bowl.svg": svg(f'<path d="{bowl}" fill="#E7C9A0"/>'),
        "2-flame.svg": svg(f'<path d="{flame}" fill="url(#f)"/>',
                           f'<linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFB25C"/>'
                           f'<stop offset="1" stop-color="{CORAL}"/></linearGradient>'),
        "3-core.svg": svg(f'<path d="{core}" fill="#FFF1C9"/>'),
    }
    groups = [
        group("Flame", [layer("Core", "3-core.svg", opacity=0.9), layer("Flame", "2-flame.svg")],
              shadow=("layer-color", 0.6), lighting="individual"),
        group("Lamp", [layer("Bowl", "1-bowl.svg")], shadow=("neutral", 0.5)),
    ]
    return (gradient("#2B2350", "#120E26"), gradient("#1A1530", "#08060F"), None), groups, assets


def opt_lotus():
    """Lotus ring: eight petals round a centre form the timer; five are lit, three still to come."""
    petal = f"M{C},{C - 120} C{C + 70},{C - 190} {C + 70},{C - 330} {C},{C - 390} C{C - 70},{C - 330} {C - 70},{C - 190} {C},{C - 120} Z"
    lit = "".join(f'<path d="{petal}" transform="rotate({45 * i} {C} {C})" fill="{CORAL}"/>' for i in range(5))
    rest = "".join(f'<path d="{petal}" transform="rotate({45 * i} {C} {C})" fill="#FFFFFF"/>' for i in range(5, 8))
    assets = {
        "1-petals-rest.svg": svg(rest),
        "2-petals-lit.svg": svg(lit),
        "3-seed.svg": svg(f'<circle cx="{C}" cy="{C}" r="78" fill="#FFFFFF"/>'),
    }
    groups = [
        group("Seed", [layer("Seed", "3-seed.svg", opacity=0.9)]),
        group("Petals", [layer("Lit", "2-petals-lit.svg", fill=("automatic", None, WHITE)), layer("Rest", "1-petals-rest.svg", opacity=0.35)],
              shadow=("layer-color", 0.5), lighting="individual"),
    ]
    return (gradient("#FFF6EE", "#F3D9CC"), gradient("#3A2430", "#160C12"), None), groups, assets


def opt_lakshya():
    """Lakshya: the archer sees only the target. One arrow, already in the centre of a glass target."""
    shaft = f'<rect x="{C - 14}" y="200" width="28" height="330" rx="14" fill="#FFFFFF" transform="rotate(-45 {C} {C})"/>'
    head = f'<path d="M{C},{C - 6} L{C - 46},{C - 96} L{C + 46},{C - 96} Z" fill="#FFFFFF" transform="rotate(-45 {C} {C})"/>'
    fletch = (f'<path d="M{C - 14},230 L{C - 70},170 L{C - 70},250 L{C - 14},300 Z M{C + 14},230 L{C + 70},170 L{C + 70},250 L{C + 14},300 Z" '
              f'fill="{CORAL_HI}" transform="rotate(-45 {C} {C})"/>')
    assets = {
        "1-target.svg": svg(f'<circle cx="{C}" cy="{C}" r="380" fill="#FFFFFF"/>'),
        "2-band.svg": svg(ring(C, C, 270, 70, CORAL) +
                          f'<circle cx="{C}" cy="{C}" r="110" fill="{CORAL}"/>'),
        "3-arrow.svg": svg(shaft + head),
        "4-fletching.svg": svg(fletch),
    }
    groups = [
        group("Arrow", [layer("Fletching", "4-fletching.svg"), layer("Arrow", "3-arrow.svg")], shadow=("neutral", 0.6)),
        group("Target", [layer("Bands", "2-band.svg", fill=("automatic", None, WHITE)), layer("Target", "1-target.svg", opacity=0.35)],
              translucency=0.5, lighting="combined"),
    ]
    return (gradient("#1F6F78", "#0E3940"), gradient("#12383D", "#061719"), None), groups, assets


def opt_bead():
    """Porcelain bead: the Porcelain theme's milky pill groove with its glass bead, as an icon."""
    assets = {
        "1-groove.svg": svg(f'<rect x="170" y="{C - 120}" width="684" height="240" rx="120" fill="#FFFFFF"/>'),
        "2-fill.svg": svg(f'<rect x="200" y="{C - 90}" width="400" height="180" rx="90" fill="url(#g)"/>',
                          '<linearGradient id="g" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#F7B6E6"/>'
                          '<stop offset="0.5" stop-color="#FFD9A8"/><stop offset="1" stop-color="#9FE6F2"/></linearGradient>'),
        "3-bead.svg": svg(f'<circle cx="600" cy="{C}" r="150" fill="#FFFFFF"/>'),
        "4-dot.svg": svg(f'<circle cx="600" cy="{C}" r="40" fill="{CORAL}"/>'),
    }
    groups = [
        group("Bead", [layer("Dot", "4-dot.svg"), layer("Bead", "3-bead.svg", opacity=0.85)], shadow=("neutral", 0.5)),
        group("Track", [layer("Fill", "2-fill.svg"), layer("Groove", "1-groove.svg", opacity=0.6)],
              translucency=0.4, lighting="combined"),
    ]
    return (gradient("#FFFFFF", "#E3E8EC"), gradient("#3B424C", "#1E2229"), None), groups, assets


def opt_sunrise():
    """Break dawn: a sun half over the horizon, its rays the minutes left. Rest is part of focus."""
    rays = "".join(
        f'<path d="{band(C, 640, 330, 44, a - 7, a + 7)}" fill="#FFFFFF"/>'
        for a in (-70, -35, 0, 35, 70))
    assets = {
        "1-sea.svg": svg('<rect x="0" y="640" width="1024" height="384" fill="#FFFFFF"/>'),
        "2-sun.svg": svg(f'<path d="M{C - 210},640 A210,210 0 0 1 {C + 210},640 Z" fill="url(#s)"/>',
                         f'<linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFC46B"/>'
                         f'<stop offset="1" stop-color="{CORAL}"/></linearGradient>'),
        "3-rays.svg": svg(rays),
    }
    groups = [
        group("Rays", [layer("Rays", "3-rays.svg", opacity=0.8)], shadow=("neutral", 0.3)),
        group("Sun", [layer("Sun", "2-sun.svg")], shadow=("layer-color", 0.6)),
        group("Sea", [layer("Sea", "1-sea.svg", opacity=0.3)], translucency=0.6, shadow=("none", 0)),
    ]
    return (gradient("#7FB6E8", "#F7C9B5"), gradient("#1B2747", "#3C2440"), None), groups, assets


OPTIONS_SPEC = [
    ("bindu", "Bindu", opt_bindu),
    ("diya", "Diya", opt_diya),
    ("lotus", "Lotus ring", opt_lotus),
    ("lakshya", "Lakshya", opt_lakshya),
    ("bead", "Porcelain bead", opt_bead),
    ("sunrise", "Break dawn", opt_sunrise),
]


# ------------------------------------------------------------------ render
def render(icon, out, rendition, px):
    subprocess.run([ICTOOL, icon, "--export-image", "--output-file", out, "--platform", "macOS",
                    "--rendition", rendition, "--width", str(px), "--height", str(px), "--scale", "1"],
                   check=True, stdout=subprocess.DEVNULL)


def sheet(rows, cols, out, px=256, pad=28, label_h=34, bg=(236, 238, 242)):
    """rows: [(label, [png paths])]; cols: column titles. Background is split light/dark per column pair."""
    from PIL import Image, ImageDraw

    w = pad + len(cols) * (px + pad) + 170
    h = label_h + pad + len(rows) * (px + pad)
    img = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(img)
    for j, title in enumerate(cols):
        x = 170 + pad + j * (px + pad)
        dark = "dark" in title.lower()
        if dark:
            d.rectangle((x - pad // 2, 0, x + px + pad // 2, h), fill=(28, 30, 36))
        d.text((x, 10), title, fill=(200, 200, 205) if dark else (60, 60, 70))
    for i, (label, pngs) in enumerate(rows):
        y = label_h + pad + i * (px + pad)
        d.text((pad, y + px // 2 - 6), label, fill=(40, 40, 50))
        for j, p in enumerate(pngs):
            tile = Image.open(p).convert("RGBA").resize((px, px), Image.LANCZOS)
            img.paste(tile, (170 + pad + j * (px + pad), y), tile)
    img.save(out, optimize=True)


def main():
    appicon()
    os.makedirs(OPTIONS, exist_ok=True)
    for slug, _, fn in OPTIONS_SPEC:
        fill, groups, assets = fn()
        write_icon(os.path.join(OPTIONS, f"{slug}.icon"), fill, groups, assets)
    print("wrote", os.path.relpath(APPICON, ROOT), "and", len(OPTIONS_SPEC), "options in", os.path.relpath(OPTIONS, ROOT))

    if "--render" not in sys.argv:
        return
    if not os.path.exists(ICTOOL):
        sys.exit("ictool not found: install Xcode 26 or later (it ships inside Icon Composer.app)")
    import tempfile

    tmp = tempfile.mkdtemp()
    every = ["Default", "Dark", "ClearLight", "ClearDark", "TintedLight", "TintedDark"]
    pngs = []
    for r in every:
        p = os.path.join(tmp, f"app-{r}.png")
        render(APPICON, p, r, 512)
        pngs.append(p)
    sheet([("Ekagra (ships)", pngs)], ["Default", "Dark", "Clear light", "Clear dark", "Tinted light", "Tinted dark"],
          os.path.join(ROOT, "design", "icons", "appicon-appearances.png"))

    some = ["Default", "Dark", "TintedDark", "ClearLight"]
    rows = [("Current: glass dial", [os.path.join(tmp, f"app-{r}.png") for r in some])]
    for slug, label, _ in OPTIONS_SPEC:
        icon = os.path.join(OPTIONS, f"{slug}.icon")
        ps = []
        for r in some:
            p = os.path.join(tmp, f"{slug}-{r}.png")
            render(icon, p, r, 512)
            ps.append(p)
        rows.append((label, ps))
    sheet(rows, ["Default", "Dark", "Tinted Dark", "Clear light"], os.path.join(OPTIONS, "options-sheet.png"))
    shutil.rmtree(tmp)
    print("rendered design/icons/appicon-appearances.png and design/icon-options/options-sheet.png")


if __name__ == "__main__":
    main()
