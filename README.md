# Ekagra

*Ekagra* (Sanskrit, from *ekagrata*): one-pointed focus. Pronounced "AY-kuh-gruh". Formerly called Focus.

A Pomodoro timer for the Mac menu bar. It runs one interval at a time, keeps the remaining time in view, and gets you to actually take the break. Your history stays on your devices: no account, no server.

<p align="center">
  <img src="docs/screenshots/aurora-light-panel.jpg" width="340" alt="The panel in the Aurora Glass theme, light">
  &nbsp;
  <img src="docs/screenshots/aurora-dark-panel.jpg" width="340" alt="The panel in the Aurora Glass theme, dark">
</p>

Status: `0.1.10` (`wip`). The macOS app runs end to end on macOS 14+ (universal Apple silicon and Intel).

## What it does

- **Menu-bar timer & 3-state icon.** The menu-bar icon stays monochrome when idle/paused, shifts its center to subtle pastel tomato red during focus, and turns pastel green during breaks — optionally alongside the time left (`18:42`). Left-click toggles the glass panel open and closed (start/pause, skip, History, Settings); right-click opens the quick menu.
- **Focus and breaks.** Focus 25 min, short break 5 min, long break 15 min after four focus intervals. All adjustable. Changes apply from the next interval.
- **Breaks you take.** Ten seconds before focus ends, a heads-up card offers **+5 min** or **Skip Break**. Then a full-screen glass break covers every display. Esc hides it, and it never locks you out. You can delay a break at most twice in a row. If you prefer, breaks can be a plain notification instead.
- **Auto-start.** Breaks, and focus after a break, can start by themselves. Focus waits through a 5-second countdown you can cancel.
- **Detailed history.** Explore **Today** (24-hour activity chart and session log), **Week** (7-day breakdown and trend), **Month** (30-day calendar heatmap), and **All** (6-month trend, lifetime totals, and streaks) — styled natively for every theme. Skipped intervals don't count; paused ones count the time that ran.
- **Global shortcuts.** ⌃⌥Space start/pause, ⌃⌥E panel, ⌃⌥S skip. They can be changed, and need no Accessibility permission.
- **Sync without an account.** Off by default. Folder sync works through any folder you choose (Google Drive, Dropbox, OneDrive, iCloud Drive…), and Export/Import makes a single backup file. iCloud is planned for the App Store build.
- **Seven themes,** defaulting to **Aurora Glass**, each in light and dark with a consistent UI, glassy overlay scrollbars, and seven timer styles you can mix with any theme.

The full behaviour is in [docs/product.md](docs/product.md).

## Screens

Shown in the default **Aurora Glass** theme in Light and Dark mode.

| | Light | Dark |
|---|---|---|
| **Panel** under the menu-bar item | <img src="docs/screenshots/aurora-light-panel.jpg" width="300"> | <img src="docs/screenshots/aurora-dark-panel.jpg" width="300"> |
| **Right-click menu** | <img src="docs/screenshots/aurora-light-menu.jpg" width="280"> | <img src="docs/screenshots/aurora-dark-menu.jpg" width="280"> |
| **Heads-up**, 10 s before the break | <img src="docs/screenshots/aurora-light-headsup.jpg" width="340"> | <img src="docs/screenshots/aurora-dark-headsup.jpg" width="340"> |
| **Full-screen break** (card over the blurred desktop) | <img src="docs/screenshots/aurora-light-break.jpg" width="320"> | <img src="docs/screenshots/aurora-dark-break.jpg" width="320"> |
| **Settings** | <img src="docs/screenshots/aurora-light-settings.jpg" width="340"> | <img src="docs/screenshots/aurora-dark-settings.jpg" width="340"> |
| **History — Week** (Today / Week / Month / All) | <img src="docs/screenshots/aurora-light-history-week.jpg" width="340"> | <img src="docs/screenshots/aurora-dark-history-week.jpg" width="340"> |
| **History — Month** (30-day heatmap & streaks) | <img src="docs/screenshots/aurora-light-history-month.jpg" width="340"> | <img src="docs/screenshots/aurora-dark-history-month.jpg" width="340"> |

The whole break screen: [light](docs/screenshots/aurora-light-break-screen.jpg), [dark](docs/screenshots/aurora-dark-break-screen.jpg).

## Themes

Pick one in Settings → Look. **Aurora Glass** is the default. Each theme follows Light and Dark Mode unless you choose one yourself (Midnight is always dark). With Reduce Transparency on, glass turns solid. With Increase Contrast on, custom themes show as High Contrast.

![Every theme's panel, light](docs/screenshots/themes-light.jpg)
![Every theme's panel, dark](docs/screenshots/themes-dark.jpg)

Left to right:

| Theme | Feel | Timer |
|---|---|---|
| **Aurora Glass (default)** | Frosted navy glass lit from inside; coral focus, cyan breaks | Dot field |
| Glass | Smoked translucent glass with diagonal studio sheen, directional specular rims, cobalt & crisp pill controls | Ring |
| Ink | Paper, no glow, no blur, SF Mono numerals | A thin bar |
| Midnight | True black and one quiet amber (always dark) | A row of dim dots |
| Forest | Moss and mist glass, Charter numerals | Falling leaves |
| Porcelain | Milky frosted glass, raised pills, pastel glass beads, matching pill orb controls | Ring in a groove with a glass bead |
| High Contrast | Solid colours, thick edges, bold type | 25 blocks, one per minute |

The timer styles are Dots, Ring, Bar, Quiet dots, Leaves, Dial and Blocks. Each theme has its own default.

## Editions

| Edition | Folder | Status |
|---|---|---|
| macOS | [`apple/`](apple/README.md) | Working build (`0.1.10`). **Current focus.** macOS 14 and later, universal (Apple silicon and Intel), sandboxed, no special permissions. |
| Android | [`android/`](android/README.md) | Skeleton only: Gradle project and the shared sync format. Not being built yet. |
| iPhone | `apple/` (later) | Not started. It will share `apple/Sources/EkagraCore` with the Mac. |

All editions follow one spec and read and write the same sync file, so a Mac and a phone can share one sync folder. Phones get a notification in place of the full-screen break.

## Layout

| Path | What |
|---|---|
| `VERSION` | Shared app version string read by the macOS bundle script (`0.1.10`). |
| `apple/` | Swift package. `EkagraCore` holds the logic: timer engine, settings, history, sync format. `Ekagra` is the SwiftUI menu-bar app. Also the tests and the build, install, notarize and VM scripts. |
| `android/` | Gradle project: `core` (pure Kotlin, sync format) and `app` (Compose shell). |
| `shared/` | The sync and backup file format (`sync-format.md`) and fixtures that both editions' tests read. |
| `docs/` | `product.md` (the spec), `release.md` (systems, entitlements, signing, notarization, App Store) and `screenshots/`. |
| `design/` | Theme mockups, Porcelain renders, icon and menu-bar glyph sources, alternative app icon directions (`icon-options/`), and tools. |
| `icon/` | App icon exports and variants. |
| `demo/` | The promo video (`ekagra-demo.mp4`) and how to re-render it. |
| `AGENT_WORKLOG.md` | Running log of what was done and why, for agents and people picking this up. |

## Build and test (macOS)

Needs Swift 6 (Xcode 16 or later).

```bash
cd apple && swift test
```

```bash
cd apple && ./scripts/bundle.sh
```

```bash
cd apple && ./scripts/install.sh
```

`bundle.sh` builds a universal `apple/build/Ekagra.app`, ad-hoc signed by default; `install.sh` builds, stops any running instance, installs to `~/Applications/Ekagra.app`, and launches it. For a Developer ID build, set `SIGN_IDENTITY` and `PROFILE` (and optionally `VERSION` and `BUILD`), then run `scripts/notarize.sh`. See [docs/release.md](docs/release.md).

Off-screen renders need no app launch:

```bash
cd apple && EKAGRA_SNAPSHOT_DIR=/tmp/ekagra-shots swift test --filter ThemeBoardTests
```

```bash
cd apple && EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests
```

For isolated VM runs, the scripts in `apple/scripts/tart/` boot a [tart](https://tart.run) macOS VM, copy the build in, drive it through `ekagra://` test links and take screenshots:

```bash
cd apple && ./scripts/tart/up.sh --window && ./scripts/tart/deploy.sh 60
cd apple && ./scripts/tart/themes.sh aurora
cd apple && ./scripts/tart/down.sh
```

Details and the test hooks are in [apple/README.md](apple/README.md).

## Privacy

No account, no analytics, and no server of its own. History and settings live in the app's sandbox container. They leave the Mac only if you turn on sync to a folder you chose, or export a backup.
