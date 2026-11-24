# App icon versions

**Shipping: the glass dial** (chosen 2026-11-24). Its Icon Composer file is `apple/Resources/AppIcon.icon`. The appearances are rendered in `design/icons/appicon-appearances.png`.

Everything else is kept for the future, not shipped.

| Where | What |
|---|---|
| `design/icon-options/*.icon` | Liquid Glass alternatives as real Icon Composer files: Bindu, Diya, Lotus ring, Lakshya, Porcelain bead, Break dawn. Compared in `options-sheet.png` (Default / Dark / Tinted dark / Clear light). |
| `design/icons/glass-*.svg` | The glass dial as flat SVG (light, dark, tinted), before Icon Composer. `make_appicon.sh` builds the fallback `apple/Resources/AppIcon.icns` from `glass-light.svg`. |
| `design/icons/frost-*.svg`, `instrument-*.svg` | Earlier studies: Soft Frost and Instrument (dropped 2026-11-21). |
| `icon/AppIcon.*`, `icon/variants/` | The first icons: classic and skeuo sets in light, dark and glass. |

To regenerate the `.icon` files and the sheets, run `python3 design/tools/make_icon_composer.py --render`. To ship an option, copy its `.icon` over `apple/Resources/AppIcon.icon`, or move it into `appicon()` in that script so a regenerate keeps it. See the "App icon" section in `apple/README.md`.
