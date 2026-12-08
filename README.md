# Ekagra

*Ekagra* (Sanskrit, from *ekagrata*): one-pointed focus. Pronounced "AY-kuh-gruh". Formerly called Focus.

A Pomodoro timer for the Mac menu bar. It runs one interval at a time, keeps the remaining time in view, and gets you to actually take the break. Your history stays on your devices: no account, no server.

<p align="center">
  <img src="docs/screenshots/aura-light-panel.jpg" width="340" alt="The panel in Aura Liquid Glass, light">
  &nbsp;
  <img src="docs/screenshots/aura-dark-panel.jpg" width="340" alt="The panel in Aura Liquid Glass, dark">
</p>

Status: `0.1.8` (`wip`). The macOS app runs end to end on macOS 14+ (universal Apple silicon and Intel).

## What it does

- **Menu-bar timer & dot icon.** The menu-bar icon always shows a full outer ring with a vivid tomato-red center dot for Focus and emerald-mint green for Breaks — optionally alongside the time left (`18:42`). Left-click toggles the glass panel open and closed (start/pause, skip, History, Settings); right-click opens the quick menu.
- **Focus and breaks.** Focus 25 min, short break 5 min, long break 15 min after four focus intervals. All adjustable. Changes apply from the next interval.
- **Breaks you take — smartly.** Ten seconds before focus ends, a heads-up card offers **+5 min** or **Skip Break** (auto-dismissing 2 seconds before the break). Then a full-screen Liquid Glass break rises with an elastic swell wave across every display. Esc hides it, and it never locks you out. Full-screen breaks automatically wait while a microphone or camera is active (calls/meetings), and focus can auto-pause after 5 or 10 minutes of inactivity — all inside the App Sandbox with zero extra macOS permissions.
- **Overtime (Flowtime) & calm chimes.** Optional **Overtime** lets focus count up past `00:00` (`+02:14`) so you never break flow mid-thought, logging your full uninterrupted stretch when you tap **Take Break**. Choose from three offline synthesized acoustic chimes (**Aura Bowl**, **Soft Bell**, **Warm Marimba**) or macOS system sounds with an independent chime volume slider.
- **Auto-start & Apple Shortcuts.** Breaks, and focus after a break, can start by themselves (focus waits through a cancellable 5-second countdown). Native **Apple Shortcuts** actions (*Start Focus*, *Pause or Resume*, *Start Break*, *Skip Interval*, *Get Status*) run silently so you can chain macOS Focus Mode, Slack, or music.
- **Detailed history.** Explore **Today** (24-hour activity chart and session log), **Week** (7-day breakdown and trend), **Month** (30-day calendar heatmap), and **All** (6-month trend, lifetime totals, and streaks) — styled natively in Aura Prism Bento cards. Skipped intervals don't count; paused ones count the time that ran.
- **Global shortcuts.** ⌃⌥Space start/pause, ⌃⌥E panel, ⌃⌥S skip. They can be changed, and need no Accessibility permission.
- **Sync without an account.** Off by default. Folder sync works through any folder you choose (Google Drive, Dropbox, OneDrive, iCloud Drive…), and Export/Import makes a single backup file. iCloud is planned for the App Store build.
- **Single Aura Liquid Glass aesthetic.** Prism Bento glass cards with System / Light / Dark modes, spectral **Halo Circle** countdown everywhere, glassy overlay scrollbars, pastel tomato red for focus, and pastel green for breaks.

The full behaviour is in [docs/product.md](docs/product.md).

## Screens

Shown in the **Aura** (Prism Bento) design in Light and Dark mode.

| | Light | Dark |
|---|---|---|
| **Panel** under the menu-bar item | <img src="docs/screenshots/aura-light-panel.jpg" width="300"> | <img src="docs/screenshots/aura-dark-panel.jpg" width="300"> |
| **Right-click menu** | <img src="docs/screenshots/aura-light-menu.jpg" width="280"> | <img src="docs/screenshots/aura-dark-menu.jpg" width="280"> |
| **Heads-up**, 10 s before the break | <img src="docs/screenshots/aura-light-headsup.jpg" width="340"> | <img src="docs/screenshots/aura-dark-headsup.jpg" width="340"> |
| **Full-screen break** (card over the blurred desktop) | <img src="docs/screenshots/aura-light-break.jpg" width="320"> | <img src="docs/screenshots/aura-dark-break.jpg" width="320"> |
| **Settings** | <img src="docs/screenshots/aura-light-settings.jpg" width="340"> | <img src="docs/screenshots/aura-dark-settings.jpg" width="340"> |
| **History — Week** (Today / Week / Month / All) | <img src="docs/screenshots/aura-light-history-week.jpg" width="340"> | <img src="docs/screenshots/aura-dark-history-week.jpg" width="340"> |
| **History — Month** (30-day heatmap & streaks) | <img src="docs/screenshots/aura-light-history-month.jpg" width="340"> | <img src="docs/screenshots/aura-dark-history-month.jpg" width="340"> |

The whole break screen: [light](docs/screenshots/aura-light-break-screen.jpg), [dark](docs/screenshots/aura-dark-break-screen.jpg).

## Appearance

Pick **System**, **Light**, or **Dark** in Settings → Appearance. With Reduce Transparency on, glass surfaces become opaque; with Increase Contrast on, Ekagra switches automatically to its high-contrast accessibility palette. Every view renders the same **Halo Circle** ring with translucent glass-glow controls — warm pastel tomato red during Focus and calm pastel green during Breaks.

## Editions

| Edition | Folder | Status |
|---|---|---|
| macOS | [`apple/`](apple/README.md) | Working build (`0.1.8`). **Current focus.** macOS 14 and later, universal (Apple silicon and Intel), sandboxed, no special permissions. |
| Android | [`android/`](android/README.md) | Skeleton only: Gradle project and the shared sync format. Not being built yet. |
| iPhone | `apple/` (later) | Not started. It will share `apple/Sources/EkagraCore` with the Mac. |

All editions follow one spec and read and write the same sync file, so a Mac and a phone can share one sync folder. Phones get a notification in place of the full-screen break.

## Layout

| Path | What |
|---|---|
| `VERSION` | Shared app version string read by the macOS bundle script (`0.1.8`). |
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
cd apple && ./scripts/tart/themes.sh aura
cd apple && ./scripts/tart/down.sh
```

Details and the test hooks are in [apple/README.md](apple/README.md).

## Privacy

No account, no analytics, and no server of its own. History and settings live in the app's sandbox container. They leave the Mac only if you turn on sync to a folder you chose, or export a backup.
