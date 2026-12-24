# App icon versions

**Shipping icon** is Relay Original in `apple/Resources/Relay.icon`. The finish studies live in `relay-original/`. See [App icon](../../apple/README.md#app-icon) for regeneration instructions. The glass dial and the historical studies below remain available.

Everything else is kept for the future, not shipped.

| Where | What |
|---|---|
| `design/icon-options/*.icon` | Liquid Glass alternatives as real Icon Composer files: Bindu, Diya, Lotus ring, Lakshya, Porcelain bead, Break dawn. Compared in `options-sheet.png` (Default / Dark / Tinted dark / Clear light). |
| `design/icons/glass-*.svg` | The glass dial as flat SVG (light, dark, tinted), before Icon Composer. `make_appicon.sh` builds the fallback `apple/Resources/AppIcon.icns` from `glass-light.svg`. |
| `design/icons/frost-*.svg`, `instrument-*.svg` | Earlier studies: Soft Frost and Instrument (dropped 2026-11-21). |
| `icon/AppIcon.*`, `icon/variants/` | The first icons: classic and skeuo sets in light, dark and glass. |

To regenerate the `.icon` files and the sheets, run `python3 design/tools/make_icon_composer.py --render`. The earlier glass dial generator leaves Relay untouched.
