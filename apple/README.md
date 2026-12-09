# Ekagra for Apple platforms

The macOS app, and later the iPhone app. Everything here is run from this folder (`cd apple`).

Product spec: [../docs/product.md](../docs/product.md). Release and permissions: [../docs/release.md](../docs/release.md).

## Layout

| Path | What |
|---|---|
| `Sources/EkagraCore/` | Timer engine (including Overtime/Flowtime), settings (`TimerFont`), history maths (dot-matrix scaling, peak hour, streaks). No UI; covered by tests. |
| `Sources/Ekagra/` | The app: D5 Dock × 1A OLED Hybrid menu-bar glyph, Direction B1 glass panel & full-screen break with Swell Wave, right-click menu, heads-up card, 1A OLED Dot-Matrix Settings & History, SmartAwareness (call/idle), offline synthesized chimes, AppIntents Shortcuts, SwiftData store, notifications. |
| `Tests/EkagraCoreTests/` | Engine and sync-format tests (`swift test`). `SharedFixtureTests` reads `../shared/fixtures/`. |
| `Resources/AppIcon.icon` | App icon as an Icon Composer file: Liquid Glass layers with default, dark, clear and tinted appearances. `bundle.sh` compiles it with `actool`. See [App icon](#app-icon). |
| `Resources/AppIcon.icns` | Flat fallback icon for toolchains older than Xcode 26, made by `../design/tools/make_appicon.sh`. |
| `Resources/*.entitlements`, `Resources/PrivacyInfo.xcprivacy` | Sandbox entitlements (local and distribution) and the privacy manifest. |
| `scripts/bundle.sh` | Builds `build/Ekagra.app`: Apple silicon (`arm64`) by default (pass `UNIVERSAL=1` for universal `arm64 + x86_64`), sandboxed, Hardened Runtime, ad-hoc signed (or Developer ID with `SIGN_IDENTITY`). Builds only; never launches. |
| `scripts/notarize.sh` | Notarizes and staples a Developer ID build. |
| `scripts/tart/` | Runs and screenshots the app inside a tart macOS VM. |

## Build and test

```bash
swift test
```

```bash
./scripts/bundle.sh
```

Run the app only inside the test VM, not on your own Mac:

```bash
./scripts/tart/up.sh
```

```bash
./scripts/tart/suite.sh
```

```bash
./scripts/tart/down.sh
```

- `up.sh` (add `--window` to see and use the VM yourself) clones the `meter-test` tart VM into `ekagra-test`, or creates it from a restore image (`EKAGRA_IPSW`). It boots the VM headless and installs a throwaway SSH key under `build/vm-tools/`.
- `deploy.sh [seconds-per-minute]` builds, copies the app into the VM and opens it there. It refuses to run if the target is not a VM (`kern.hv_vmm_present`).
- `suite.sh` takes light and dark screenshots of every surface into `build/vm-tools/shots/<time>/`.
- Off-screen Aura Prism Bento renders, no app launch (safe on the host): `EKAGRA_SNAPSHOT_DIR=/some/folder swift test --filter ThemeBoardTests` writes `aura-light.png` / `aura-dark.png` of the panel, Settings rows and heads-up. `EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests` regenerates the README screenshots. Without the variable the tests skip.
- `perf.sh [theme] [seconds]` measures the app's CPU, memory and energy in the VM for each state (idle, focus with each window open, break screen up and hidden), using `top`. Run `deploy.sh 60` just before.
- `themes.sh [theme …]` screenshots the UI (`aura`) in light and dark: break screen, panel, menu, Settings, History and heads-up, into `build/vm-tools/shots/themes-<time>/`.

Keyboard shortcut check: `build/vm-tools/keys-test.sh` (local, ignored). Over VNC, vncdotool's `meta` arrives in macOS as Option and `alt` as Command, so ⌃⌥Space is sent as `ctrl-meta-space`.

### Test hooks

These are for the VM scripts, and work only when the app is launched with `EKAGRA_TEST_HOOKS=1` (the scripts do this). A normal launch ignores them.

- `EKAGRA_SECONDS_PER_MINUTE=1`: a "minute" lasts 1 second, so a 25-minute focus takes 25 s.
- `EKAGRA_SUPPORT_DIR=name`: history folder name inside the app's Application Support (the sandbox keeps it in the container).
- `EKAGRA_AUTOSTART=1`: starts a focus interval at launch.
- URL commands: `ekagra://panel`, `menu`, `settings`, `history`, `close-windows`, `start`, `pause`, `start-break`, `start-focus`, `skip`, `delay`, `end-break`, `hide-break`, `headsup` and `quit`. Appearance switches: `ekagra://appearance/<system|light|dark>` (`ekagra://theme/<id>` and `ekagra://timer/<style>` resolve to the single Aura theme and Halo Circle).

## App icon

`Resources/AppIcon.icon` is an Icon Composer document written by a script, not by hand. It is the glass dial in four groups (back to front: Haze, Dial, Arc, Knob) over a gradient fill. Each layer is a flat SVG, or a PNG for the soft haze, on a 1024 px square canvas with no mask. The system adds the rounded-rect mask, the specular highlights, translucency and shadows. Dark overrides and tinted (mono) overrides live in `icon.json`; the system derives the clear and tinted renditions from the mono settings.

To regenerate the icon and its previews (from the repo root, needs Pillow and Xcode 26+):

```bash
python3 design/tools/make_icon_composer.py --render
```

- This rewrites `Resources/AppIcon.icon`.
- `--render` uses Apple's `ictool`, inside Icon Composer.app, to draw every appearance into `design/icons/appicon-appearances.png`. It also draws the alternative directions in `design/icon-options/*.icon` into `design/icon-options/options-sheet.png`.
- To fine-tune by hand, open the `.icon` in Icon Composer (Xcode → Open Developer Tool), but the script will overwrite manual edits; port them back into the script.
- `bundle.sh` runs `actool` on the `.icon`. That writes `Assets.car` (the Liquid Glass icon for macOS 26+, plus flat 16–1024 px images for macOS 14–15) and `AppIcon.icns`, and sets `CFBundleIconName`. If `actool` can't read `.icon` files (Xcode before 26), it copies the flat `Resources/AppIcon.icns` instead.
- To check a build without launching it: `assetutil --info build/Ekagra.app/Contents/Resources/Assets.car` should list `IconImageStack` for `NSAppearanceNameAqua`, `NSAppearanceNameDarkAqua` and `ISAppearanceTintable`.

To ship one of the options instead, copy its `design/icon-options/<name>.icon` over `Resources/AppIcon.icon` (or move it into `appicon()` in the script).

## Sync

Settings → Sync offers **Off** and **Folder** (a folder you pick, for example in Google Drive, Dropbox, OneDrive or iCloud Drive), plus **Export…** and **Import…** of a backup file. The file format is in [../shared/sync-format.md](../shared/sync-format.md).

**iCloud** appears only in a build signed with a team that owns the container `iCloud.com.king.ekagra`, which is planned for the App Store release. The ad-hoc build doesn't show it.

## iPhone later

When the iPhone app starts, it gets its own target next to `Sources/Ekagra`, sharing `EkagraCore`. Phones have no full-screen break: a break is a notification (and a Live Activity on iPhone).
