#!/usr/bin/env python3
"""Generate the Ekagra app-icon studies and menu-bar glyphs as SVG.

Run from apps/ekagra:  python3 design/tools/make_icons.py
Writes design/icons/*.svg and design/menubar/*.svg. No dependencies.
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ICONS = os.path.join(HERE, "..", "icons")
MENUBAR = os.path.join(HERE, "..", "menubar")

CORAL_HI, CORAL, CORAL_LO = "#FF8A66", "#F0583A", "#C93A22"
MINT_HI, MINT, MINT_LO = "#8BF0CF", "#3CC79F", "#1E8F70"


# ---------------------------------------------------------------- geometry
def squircle(x, y, size, n=5.0, steps=180):
    """macOS-style superellipse body."""
    a = size / 2
    cx, cy = x + a, y + a
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        px = cx + a * math.copysign(abs(c) ** (2 / n), c)
        py = cy + a * math.copysign(abs(s) ** (2 / n), s)
        pts.append(f"{px:.1f},{py:.1f}")
    return "M" + " L".join(pts) + " Z"


def polar(cx, cy, r, deg):
    """deg measured clockwise from 12 o'clock."""
    t = math.radians(deg - 90)
    return cx + r * math.cos(t), cy + r * math.sin(t)


def arc(cx, cy, r, a0, a1):
    x0, y0 = polar(cx, cy, r, a0)
    x1, y1 = polar(cx, cy, r, a1)
    large = 1 if (a1 - a0) % 360 > 180 else 0
    return f"M{x0:.2f},{y0:.2f} A{r},{r} 0 {large} 1 {x1:.2f},{y1:.2f}"


def ticks(cx, cy, r_out, count, long_every, long_len, short_len, color, long_w, short_w, op_long=1, op_short=0.55):
    out = []
    for i in range(count):
        deg = 360 * i / count
        is_long = i % long_every == 0
        ln = long_len if is_long else short_len
        x0, y0 = polar(cx, cy, r_out, deg)
        x1, y1 = polar(cx, cy, r_out - ln, deg)
        out.append(
            f'<line x1="{x0:.1f}" y1="{y0:.1f}" x2="{x1:.1f}" y2="{y1:.1f}" stroke="{color}" '
            f'stroke-width="{long_w if is_long else short_w}" stroke-linecap="round" '
            f'opacity="{op_long if is_long else op_short}"/>'
        )
    return "\n".join(out)


BODY = squircle(100, 100, 824)
C = 512


def wrap(defs, body, mono=False):
    mono_defs = (
        '<filter id="mono"><feColorMatrix type="saturate" values="0"/>'
        '<feComponentTransfer><feFuncR type="linear" slope="1.05"/><feFuncG type="linear" slope="1.05"/>'
        '<feFuncB type="linear" slope="1.05"/></feComponentTransfer></filter>'
        if mono
        else ""
    )
    open_g = '<g filter="url(#mono)">' if mono else "<g>"
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">\n'
        f"<defs>\n<clipPath id=\"body\"><path d=\"{BODY}\"/></clipPath>\n"
        '<filter id="drop" x="-20%" y="-20%" width="140%" height="150%">'
        '<feGaussianBlur in="SourceAlpha" stdDeviation="22"/><feOffset dy="22" result="b"/>'
        '<feComponentTransfer><feFuncA type="linear" slope="0.32"/></feComponentTransfer>'
        '<feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>\n'
        '<filter id="soft" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="26"/></filter>\n'
        '<filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="14"/></filter>\n'
        '<filter id="grain"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" stitchTiles="stitch"/>'
        '<feColorMatrix type="saturate" values="0"/><feComponentTransfer><feFuncA type="linear" slope="0.06"/></feComponentTransfer></filter>\n'
        f"{mono_defs}{defs}\n</defs>\n{open_g}\n{body}\n</g>\n</svg>\n"
    )


# ------------------------------------------------------------- Soft Frost
def frost(dark=False, mono=False):
    if dark:
        b0, b1, dot = "#343844", "#17191F", "#FFFFFF"
        d0, d1, d2 = "#4A4F5C", "#2C3039", "#22252C"
        groove, groove_edge, tick = "#14161B", "#3E434F", "#8C92A3"
        knob0, knob1, rim_op, hl = "#5A606E", "#2E323B", 0.55, 0.18
    else:
        b0, b1, dot = "#FBFBFD", "#DADDE6", "#8A90A2"
        d0, d1, d2 = "#FFFFFF", "#EEF0F5", "#E2E5EC"
        groove, groove_edge, tick = "#D3D7E1", "#FFFFFF", "#A4A9B8"
        knob0, knob1, rim_op, hl = "#FFFFFF", "#E4E7EE", 0.9, 0.9

    defs = f"""
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{b0}"/><stop offset="1" stop-color="{b1}"/></linearGradient>
<radialGradient id="disc" cx="0.42" cy="0.32" r="0.85"><stop offset="0" stop-color="{d0}"/><stop offset="0.7" stop-color="{d1}"/><stop offset="1" stop-color="{d2}"/></radialGradient>
<radialGradient id="knob" cx="0.4" cy="0.3" r="0.9"><stop offset="0" stop-color="{knob0}"/><stop offset="1" stop-color="{knob1}"/></radialGradient>
<linearGradient id="arc" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{CORAL_HI}"/><stop offset="1" stop-color="{CORAL}"/></linearGradient>
<linearGradient id="iris" x1="0" y1="0" x2="1" y2="0">
  <stop offset="0" stop-color="#F7B6E6"/><stop offset="0.35" stop-color="#FFD9A8"/><stop offset="0.55" stop-color="#E8F7A6"/>
  <stop offset="0.75" stop-color="#9FE6F2"/><stop offset="1" stop-color="#A9C4FF"/></linearGradient>
<pattern id="dots" width="32" height="32" patternUnits="userSpaceOnUse"><circle cx="16" cy="16" r="2.2" fill="{dot}" opacity="{0.10 if dark else 0.16}"/></pattern>
<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="{hl}"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>
"""
    body = f"""
<path d="{BODY}" fill="url(#bg)" filter="url(#drop)"/>
<g clip-path="url(#body)">
  <rect x="100" y="100" width="824" height="824" fill="url(#dots)"/>
  <ellipse cx="610" cy="760" rx="300" ry="90" fill="url(#iris)" opacity="{rim_op * 0.8}" filter="url(#soft)"/>
  <rect x="100" y="100" width="824" height="824" filter="url(#grain)"/>
</g>
<path d="{BODY}" fill="none" stroke="#FFFFFF" stroke-opacity="{0.5 if dark else 0.95}" stroke-width="4"/>
<!-- frosted dial -->
<circle cx="{C}" cy="{C + 18}" r="304" fill="#000" opacity="{0.35 if dark else 0.12}" filter="url(#soft)"/>
<circle cx="{C}" cy="{C}" r="300" fill="url(#disc)"/>
<path d="{arc(C, C, 296, 95, 265)}" fill="none" stroke="url(#iris)" stroke-width="10" stroke-linecap="round" opacity="{rim_op}" filter="url(#glow)"/>
<circle cx="{C}" cy="{C}" r="298" fill="none" stroke="url(#sheen)" stroke-width="5"/>
{ticks(C, C, 270, 12, 3, 22, 12, tick, 7, 5, 0.9, 0.6)}
<!-- recessed groove + progress -->
<circle cx="{C}" cy="{C}" r="200" fill="none" stroke="{groove}" stroke-width="58"/>
<circle cx="{C}" cy="{C + 3}" r="229" fill="none" stroke="{groove_edge}" stroke-width="3" opacity="0.7"/>
<path d="{arc(C, C, 200, 0, 250)}" fill="none" stroke="{CORAL}" stroke-width="40" stroke-linecap="round" opacity="0.45" filter="url(#glow)"/>
<path d="{arc(C, C, 200, 0, 250)}" fill="none" stroke="url(#arc)" stroke-width="40" stroke-linecap="round"/>
<path d="{arc(C, C, 206, 6, 120)}" fill="none" stroke="#FFFFFF" stroke-width="8" stroke-linecap="round" opacity="0.35"/>
<!-- knob -->
<circle cx="{C}" cy="{C + 14}" r="104" fill="#000" opacity="{0.4 if dark else 0.14}" filter="url(#glow)"/>
<circle cx="{C}" cy="{C}" r="100" fill="url(#knob)"/>
<circle cx="{C}" cy="{C}" r="98" fill="none" stroke="#FFFFFF" stroke-opacity="{0.25 if dark else 1}" stroke-width="4"/>
<rect x="{C - 7}" y="{C - 52}" width="14" height="104" rx="7" fill="{CORAL}"/>
"""
    return wrap(defs, body, mono)


# ------------------------------------------------------------ Instrument
def instrument(dark=True, mono=False):
    if dark:
        b0, b1 = "#2E3546", "#12151D"
        bez0, bez1, bez2 = "#6A7385", "#262B36", "#0B0D12"
        face0, face1, tick, edge = "#1A1E28", "#0A0C11", "#C9D0DE", "#FFFFFF"
        k0, k1, k2, groove = "#5C6475", "#2C313C", "#191C23", "#0D0F14"
        lume_op = 1
    else:
        b0, b1 = "#F1F3F7", "#BFC5D0"
        bez0, bez1, bez2 = "#FFFFFF", "#AEB5C2", "#7E8696"
        face0, face1, tick, edge = "#F7F8FA", "#DCE0E7", "#3A4050", "#FFFFFF"
        k0, k1, k2, groove = "#FFFFFF", "#D3D8E1", "#A9B0BD", "#8A91A0"
        lume_op = 0.95

    defs = f"""
<linearGradient id="bg" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="{b0}"/><stop offset="1" stop-color="{b1}"/></linearGradient>
<linearGradient id="bezel" x1="0.2" y1="0" x2="0.8" y2="1"><stop offset="0" stop-color="{bez0}"/><stop offset="0.55" stop-color="{bez1}"/><stop offset="1" stop-color="{bez2}"/></linearGradient>
<radialGradient id="face" cx="0.5" cy="0.35" r="0.8"><stop offset="0" stop-color="{face0}"/><stop offset="1" stop-color="{face1}"/></radialGradient>
<linearGradient id="knob" x1="0.2" y1="0" x2="0.8" y2="1"><stop offset="0" stop-color="{k0}"/><stop offset="0.6" stop-color="{k1}"/><stop offset="1" stop-color="{k2}"/></linearGradient>
<linearGradient id="lume" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{CORAL_HI}"/><stop offset="1" stop-color="{CORAL}"/></linearGradient>
<linearGradient id="topedge" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="{0.35 if dark else 0.9}"/><stop offset="0.25" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>
"""
    body = f"""
<path d="{BODY}" fill="url(#bg)" filter="url(#drop)"/>
<g clip-path="url(#body)"><rect x="100" y="100" width="824" height="824" filter="url(#grain)"/></g>
<path d="{BODY}" fill="none" stroke="url(#topedge)" stroke-width="6"/>
<!-- machined bezel and recessed face -->
<circle cx="{C}" cy="{C + 20}" r="330" fill="#000" opacity="{0.55 if dark else 0.22}" filter="url(#soft)"/>
<circle cx="{C}" cy="{C}" r="330" fill="url(#bezel)"/>
<circle cx="{C}" cy="{C}" r="296" fill="{'#05070A' if dark else '#9AA1AE'}"/>
<circle cx="{C}" cy="{C + 4}" r="290" fill="url(#face)"/>
{ticks(C, C, 272, 60, 5, 34, 16, tick, 7, 4, 0.95, 0.45)}
<!-- lume arc -->
<path d="{arc(C, C, 214, 0, 250)}" fill="none" stroke="{CORAL}" stroke-width="30" stroke-linecap="round" opacity="{0.8 * lume_op}" filter="url(#glow)"/>
<path d="{arc(C, C, 214, 0, 250)}" fill="none" stroke="url(#lume)" stroke-width="20" stroke-linecap="round" opacity="{lume_op}"/>
<path d="{arc(C, C, 214, 250, 360)}" fill="none" stroke="{tick}" stroke-width="4" stroke-dasharray="2 14" stroke-linecap="round" opacity="0.4"/>
<!-- pointer -->
<g transform="rotate(250 {C} {C})"><path d="M{C},{C - 262} l-16,-30 h32 z" fill="{CORAL}"/></g>
<!-- capsule knob with double groove -->
<circle cx="{C}" cy="{C + 18}" r="128" fill="#000" opacity="{0.6 if dark else 0.25}" filter="url(#glow)"/>
<circle cx="{C}" cy="{C}" r="124" fill="url(#knob)"/>
<circle cx="{C}" cy="{C}" r="121" fill="none" stroke="{edge}" stroke-opacity="{0.22 if dark else 0.9}" stroke-width="4"/>
<rect x="{C - 10}" y="{C - 84}" width="20" height="168" rx="10" fill="{groove}"/>
<rect x="{C - 7}" y="{C - 80}" width="5" height="160" rx="2.5" fill="#FFFFFF" opacity="{0.14 if dark else 0.7}"/>
<circle cx="{C}" cy="{C - 60}" r="7" fill="{CORAL}"/>
"""
    return wrap(defs, body, mono)


# ------------------------------------------------------------- menu bar
def glyph(inner, size=18):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18" width="{size}" height="{size}">'
        f'<g fill="none" stroke="#000" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">{inner}</g></svg>\n'
    )


def wedge(frac, r=5.2):
    if frac >= 0.999:
        return f'<circle cx="9" cy="9" r="{r}" fill="#000" stroke="none"/>'
    if frac <= 0.001:
        return ""
    x1, y1 = polar(9, 9, r, 360 * frac)
    large = 1 if frac > 0.5 else 0
    return f'<path d="M9,9 L9,{9 - r} A{r},{r} 0 {large} 1 {x1:.2f},{y1:.2f} Z" fill="#000" stroke="none"/>'


MENUBAR_GLYPHS = {
    # running focus: ring + filled remaining wedge (echoes the dial)
    "focus": '<circle cx="9" cy="9" r="7.25"/>' + wedge(0.7),
    # break: ring with an open gap at the top and a small rest dot
    "break": f'<path d="{arc(9, 9, 7.25, 40, 320)}"/><circle cx="9" cy="9" r="2.1" fill="#000" stroke="none"/>',
    # paused: ring + two bars
    "paused": '<circle cx="9" cy="9" r="7.25"/><path d="M7 6.2v5.6M11 6.2v5.6"/>',
    # idle / ready: ring + 12 o'clock tick
    "idle": '<circle cx="9" cy="9" r="7.25"/><path d="M9 4.6v4.4"/><circle cx="9" cy="9" r="1.1" fill="#000" stroke="none"/>',
    # done / waiting for you: ring + check
    "done": '<circle cx="9" cy="9" r="7.25"/><path d="M6 9.3l2 2 4-4.4"/>',
}
for f in (1.0, 0.75, 0.5, 0.25):
    MENUBAR_GLYPHS[f"arc-{int(f * 100)}"] = (
        '<circle cx="9" cy="9" r="7.25" opacity="0.3"/>'
        + (f'<path d="{arc(9, 9, 7.25, 0, 360 * f - 0.01)}" stroke-width="2"/>' if f < 1 else '<circle cx="9" cy="9" r="7.25" stroke-width="2"/>')
        + wedge(f, 3.6)
    )


# ------------------------------------------------- Soft Frost on glass (chosen)
def frost_glass(dark=False, mono=False):
    """Soft Frost rebuilt on macOS-style glass: a clear dial over a soft, lit backdrop."""
    if dark:
        b0, b1 = "#252A3A", "#0D0F16"
        blob1, blob2, blob3 = CORAL, "#7A5CFF", "#2FB5C8"
        blob_op = 0.55
        glass, glass_op, rim_hi, rim_lo = "#FFFFFF", 0.10, 0.75, 0.18
        groove, groove_op, tick, knob_op = "#000000", 0.35, "#FFFFFF", 0.16
    else:
        b0, b1 = "#FBFAFA", "#DFE3EC"
        blob1, blob2, blob3 = "#FF9A7A", "#C9B8FF", "#9FDDF2"
        blob_op = 0.75
        glass, glass_op, rim_hi, rim_lo = "#FFFFFF", 0.42, 1.0, 0.35
        groove, groove_op, tick, knob_op = "#2A3050", 0.10, "#2A3050", 0.7

    defs = f"""
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{b0}"/><stop offset="1" stop-color="{b1}"/></linearGradient>
<filter id="haze" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="70"/></filter>
<linearGradient id="rim" x1="0.15" y1="0" x2="0.85" y2="1">
  <stop offset="0" stop-color="#FFFFFF" stop-opacity="{rim_hi}"/><stop offset="0.35" stop-color="#FFFFFF" stop-opacity="{rim_lo * 0.4}"/>
  <stop offset="0.7" stop-color="#FFFFFF" stop-opacity="{rim_lo * 0.4}"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="{rim_hi * 0.7}"/></linearGradient>
<radialGradient id="pane" cx="0.35" cy="0.25" r="0.9"><stop offset="0" stop-color="{glass}" stop-opacity="{glass_op * 1.5}"/><stop offset="1" stop-color="{glass}" stop-opacity="{glass_op * 0.6}"/></radialGradient>
<linearGradient id="arc" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{CORAL_HI}"/><stop offset="1" stop-color="{CORAL}"/></linearGradient>
<linearGradient id="iris" x1="0" y1="0" x2="1" y2="0">
  <stop offset="0" stop-color="#F7B6E6"/><stop offset="0.35" stop-color="#FFD9A8"/><stop offset="0.55" stop-color="#E8F7A6"/>
  <stop offset="0.75" stop-color="#9FE6F2"/><stop offset="1" stop-color="#A9C4FF"/></linearGradient>
"""
    body = f"""
<path d="{BODY}" fill="url(#bg)" filter="url(#drop)"/>
<g clip-path="url(#body)">
  <circle cx="330" cy="300" r="230" fill="{blob1}" opacity="{blob_op}" filter="url(#haze)"/>
  <circle cx="740" cy="420" r="210" fill="{blob2}" opacity="{blob_op * 0.8}" filter="url(#haze)"/>
  <circle cx="560" cy="800" r="240" fill="{blob3}" opacity="{blob_op * 0.7}" filter="url(#haze)"/>
  <rect x="100" y="100" width="824" height="824" filter="url(#grain)"/>
</g>
<path d="{BODY}" fill="none" stroke="url(#rim)" stroke-width="5"/>
<!-- clear glass dial -->
<circle cx="{C}" cy="{C + 22}" r="300" fill="#000" opacity="{0.35 if dark else 0.10}" filter="url(#soft)"/>
<circle cx="{C}" cy="{C}" r="300" fill="url(#pane)"/>
<circle cx="{C}" cy="{C}" r="298" fill="none" stroke="url(#rim)" stroke-width="6"/>
<path d="{arc(C, C, 292, 110, 250)}" fill="none" stroke="url(#iris)" stroke-width="10" stroke-linecap="round" opacity="{0.45 if dark else 0.8}" filter="url(#glow)"/>
{ticks(C, C, 268, 12, 3, 22, 12, tick, 7, 5, 0.55, 0.3)}
<circle cx="{C}" cy="{C}" r="200" fill="none" stroke="{groove}" stroke-opacity="{groove_op}" stroke-width="54"/>
<path d="{arc(C, C, 200, 0, 250)}" fill="none" stroke="{CORAL}" stroke-width="42" stroke-linecap="round" opacity="0.5" filter="url(#glow)"/>
<path d="{arc(C, C, 200, 0, 250)}" fill="none" stroke="url(#arc)" stroke-width="40" stroke-linecap="round"/>
<path d="{arc(C, C, 208, 8, 110)}" fill="none" stroke="#FFFFFF" stroke-width="7" stroke-linecap="round" opacity="0.45"/>
<!-- glass knob -->
<circle cx="{C}" cy="{C + 12}" r="100" fill="#000" opacity="{0.35 if dark else 0.10}" filter="url(#glow)"/>
<circle cx="{C}" cy="{C}" r="98" fill="url(#pane)"/>
<circle cx="{C}" cy="{C}" r="96" fill="none" stroke="url(#rim)" stroke-width="5"/>
<circle cx="{C}" cy="{C}" r="98" fill="#FFFFFF" opacity="{0.04 if dark else knob_op * 0.3}"/>
<rect x="{C - 7}" y="{C - 50}" width="14" height="100" rx="7" fill="{CORAL}"/>
"""
    return wrap(defs, body, mono)


def main():
    os.makedirs(ICONS, exist_ok=True)
    os.makedirs(MENUBAR, exist_ok=True)
    files = {
        "glass-light.svg": frost_glass(False),
        "glass-dark.svg": frost_glass(True),
        "glass-tinted.svg": frost_glass(False, mono=True),
        "frost-light.svg": frost(False),
        "frost-dark.svg": frost(True),
        "frost-tinted.svg": frost(False, mono=True),
        "instrument-dark.svg": instrument(True),
        "instrument-light.svg": instrument(False),
        "instrument-tinted.svg": instrument(True, mono=True),
    }
    for name, svg in files.items():
        with open(os.path.join(ICONS, name), "w") as fh:
            fh.write(svg)
    for name, inner in MENUBAR_GLYPHS.items():
        with open(os.path.join(MENUBAR, f"{name}.svg"), "w") as fh:
            fh.write(glyph(inner))
    print("icons:", ", ".join(files))
    print("menubar:", ", ".join(MENUBAR_GLYPHS))


if __name__ == "__main__":
    main()
