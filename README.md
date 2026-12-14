<p align="center">
  <img src="apple/Resources/AppIcon-1024.png" width="104" alt="Ekagra Dark Obsidian Liquid Glass app icon">
</p>

<h1 align="center">Ekagra</h1>

<p align="center">
  <em>Ekagra</em> (Sanskrit, from <em>ekagrata</em>): one-pointed focus. Pronounced "AY-kuh-gruh".<br>
  A calm, native Liquid Glass Pomodoro timer for the Mac menu bar — zero account, zero server, zero clutter.
</p>

<p align="center">
  <img src="docs/screenshots/ekagra-demo.gif" width="760" alt="Ekagra 0.2.2 animated demo — Focus Panel, B1 Bold Pie Dial Menu Bar Icon, Crystal Glass Break, 1A Dot-Matrix History and Settings">
</p>

<p align="center">
  <strong>Version <code>0.2.3</code> (build 12)</strong> · macOS 14+ (Apple silicon default, optional universal) · App Sandbox ·
  <a href="demo/ekagra-demo.mp4">Watch 1080p demo (MP4)</a>
</p>

---

## What's new in 0.2.3

- Manual backups can be password protected. Keep the password safe. Folder sync and unprotected exports contain readable settings, device names, timestamps and session labels.
- A floating glass timer stays above other windows. Drag the digits to move it. In Settings → Floating timer, choose Standard or Compact, adjust opacity, or enable click-through. Compact keeps the progress ring and play/pause control and hides Skip.
- Smart Breaks checks for active calls when an alert is due. Idle detection sleeps until the earliest possible pause.
- History loads in the background, reuses daily totals, and updates chart highlights as the pointer moves.
- Folder sync skips unchanged peer histories. Ekagra also prepares chimes during focus and groups rapid settings edits into one save.

## Highlights

- **B1 Bold Pie Dial Menu-Bar Icon.** Engineered for instant arm’s-length visibility at `18×18 pt`: a bold monochrome outer ring with a 12-o’clock hand & center dot at idle/completion (no checkmark), thick solid **twin pause bars (`||`)** when paused, a vivid **24-step solid coral (Focus) or emerald (Break) pie wedge** sweeping clockwise as time drains, and a solid coral disc with a crisp white **`+`** in Overtime.
- **6 Timer Fonts (Aura Dot Matrix default).** Switch live between **Aura Dot Matrix** (Nothing OS 5×7 circular LED grid), **Geometric Hairline**, **SF Rounded**, **SF Ultra-Light**, **SF Mono**, and **New York Serif** in Settings — applied consistently across the Start Panel, Break screen, Heads-Up card, History hero totals, and live Settings cadence readout.
- **Direction B1 Crystal Glass Break & Start Panel.** A single ultra-translucent crystal glass slab over the full-screen blurred desktop with an enlarged spectral **Halo Circle** dial and elastic **Swell Wave** entry/exit transitions. Controls rest subtly faded and bloom smoothly to full clarity on hover. `Esc` always hides the break screen — it never locks you out.
- **1A Precision OLED Dot-Matrix History.** Compact crystal-glass instrument across **Today** (hourly dot-pulse + session strip), **Week** (7-day dot columns + average rhythm guide), **Month** (30-day graduated dot constellation linked by a glowing emerald streak thread), and **All** (6-month dot matrix + lifetime stats), paired with a 3-column whispered stat strip.
- **1A Precision OLED Settings.** Live dot-matrix cadence hero (`25:00`), coral & emerald OLED `DotStepper` sliders with outer Halo rings, matte-flat OLED toggles, and crisp micro-dot section headers.
- **Smart Breaks, Overtime & Offline Acoustic Chimes.** Full-screen breaks automatically defer while your microphone or camera is active (calls/meetings), focus can auto-pause after 5 or 10 minutes of inactivity, optional **Overtime (Flowtime)** counts up past `00:00` (`+02:14`) so you never break flow mid-thought, and three offline synthesized chimes (**Aura Bowl**, **Soft Bell**, **Warm Marimba**) play at an independent volume — all inside the App Sandbox with zero extra macOS permissions.
- **Apple Shortcuts & Global Hotkeys.** Native **AppIntents** (*Start Focus*, *Pause or Resume*, *Start Break*, *Skip Interval*, *Get Status*) plus customizable global shortcuts (`⌃⌥Space` start/pause, `⌃⌥E` panel, `⌃⌥S` skip) needing no Accessibility permission.
- **Dark Obsidian & Light Pearl Liquid Glass App Icon.** Native Xcode Icon Composer `.icon` stack with macOS Default, Dark, Clear Light/Dark, and Tinted Light/Dark appearances.
- **Local-First Sync without an Account.** Off by default. Sync across Macs through any folder you choose (iCloud Drive, Dropbox, Google Drive, OneDrive) or export/import a single backup file.

The full product specification is in [docs/product.md](docs/product.md).

---

## B1 Menu-Bar Icon States

<p align="center">
  <img src="docs/screenshots/aura-menubar-m2.jpg" width="760" alt="Ekagra B1 Bold Pie Dial menu-bar icon across Dark and Light macOS menu bars">
</p>

---

## Screens

All views rendered natively in **Aura Liquid Glass** (Light and Dark mode).

| Surface | Light | Dark |
|---|---|---|
| **Start / Focus Panel** (under menu bar) | <img src="docs/screenshots/aura-light-panel.jpg" width="300" alt="Panel light"> | <img src="docs/screenshots/aura-dark-panel.jpg" width="300" alt="Panel dark"> |
| **Full-Screen Crystal Glass Break** | <img src="docs/screenshots/aura-light-break.jpg" width="300" alt="Break light"> | <img src="docs/screenshots/aura-dark-break.jpg" width="300" alt="Break dark"> |
| **1A History — Week** (Today / Week / Month / All) | <img src="docs/screenshots/aura-light-history-week.jpg" width="300" alt="History week light"> | <img src="docs/screenshots/aura-dark-history-week.jpg" width="300" alt="History week dark"> |
| **1A History — Month** (Dot constellation & streak thread) | <img src="docs/screenshots/aura-light-history-month.jpg" width="300" alt="History month light"> | <img src="docs/screenshots/aura-dark-history-month.jpg" width="300" alt="History month dark"> |
| **1A Settings** (Live cadence hero & OLED controls) | <img src="docs/screenshots/aura-light-settings.jpg" width="300" alt="Settings light"> | <img src="docs/screenshots/aura-dark-settings.jpg" width="300" alt="Settings dark"> |
| **Heads-Up Card** (10 s before break, auto-dismisses at 2 s) | <img src="docs/screenshots/aura-light-headsup.jpg" width="320" alt="Heads-up light"> | <img src="docs/screenshots/aura-dark-headsup.jpg" width="320" alt="Heads-up dark"> |
| **Right-Click Quick Menu** | <img src="docs/screenshots/aura-light-menu.jpg" width="270" alt="Menu light"> | <img src="docs/screenshots/aura-dark-menu.jpg" width="270" alt="Menu dark"> |

Full-display break screen: [Light](docs/screenshots/aura-light-break-screen.jpg) · [Dark](docs/screenshots/aura-dark-break-screen.jpg).

### App Icon Appearances

<p align="center">
  <img src="design/icons/appicon-appearances.png" width="760" alt="Ekagra Dark Obsidian Default and Light Pearl macOS Icon Composer appearances">
</p>

---

## Appearance & Accessibility

Pick **System**, **Light**, or **Dark** in Settings → Appearance. With macOS **Reduce Transparency** enabled, glass surfaces render cleanly opaque; with **Increase Contrast** enabled, Ekagra switches automatically to its high-contrast accessibility palette. Every window shares the same two-accent language: pastel tomato red (`#E87461`) for Focus and pastel emerald green (`#4EB987`) for Breaks and streaks.

---

## Editions

| Edition | Folder | Status |
|---|---|---|
| **macOS** | [`apple/`](apple/README.md) | **Working release (`0.2.3`).** macOS 14+, Apple silicon (`arm64`) default (`UNIVERSAL=1` opt-in), App Sandbox, Hardened Runtime, zero extra TCC permissions. |
| **Android** | [`android/`](android/README.md) | Core skeleton (`0.2.3`): Gradle project + shared Kotlin sync format. |
| **iPhone** | `apple/` (planned) | Will share `apple/Sources/EkagraCore` with macOS. |

All editions share one spec and sync file format (`shared/sync-format.md`) so a Mac and a phone can share the same sync folder.

---

## Repository Layout

| Path | What |
|---|---|
| `VERSION` | Shared app version (`0.2.3`) read by `apple/scripts/bundle.sh`. |
| `apple/` | Swift package: `EkagraCore` (timer engine, settings, history math, sync archive) and `Ekagra` (SwiftUI + AppKit macOS app), unit/snapshot tests, and build/install/notarize scripts. |
| `android/` | Gradle project: `core` (pure Kotlin, sync format) and `app` (Compose shell). |
| `shared/` | Cross-platform sync/backup format (`sync-format.md`) and shared JSON fixtures. |
| `docs/` | `product.md`, `release.md`, and `screenshots/` (including `ekagra-demo.gif` and `aura-menubar-m2.jpg`). |
| `design/` | Icon Composer generator (`tools/make_icon_composer.py`), Dark Obsidian & Light Pearl icon packs, and design studies. |
| `demo/` | 1080p promo video pipeline (`scene.html`, `render.mjs`, `ekagra-demo.mp4`). |

---

## Build, Test & Install (macOS)

Requires Swift 6 (Xcode 16+ / Xcode 26+ for Icon Composer `.icon` compilation).

```bash
# Run unit and security/glyph tests
cd apple && swift test

# Build Apple silicon (arm64) apple/build/Ekagra.app (pass UNIVERSAL=1 for Intel+arm64)
cd apple && ./scripts/bundle.sh

# Build, stop any running copy, install to ~/Applications/Ekagra.app, and launch
cd apple && ./scripts/install.sh
```

Regenerate all README screenshots off screen without launching the app:

```bash
cd apple && EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests
```

For Developer ID signing, notarization, and isolated `tart` VM test runs, see [docs/release.md](docs/release.md) and [apple/README.md](apple/README.md).

---

## Privacy

No account, no analytics, no telemetry, and no backend server. History and settings stay inside the macOS App Sandbox container and leave your Mac only if you turn on folder sync or export a backup file.
