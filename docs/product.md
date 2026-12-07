# Ekagra

The name is Sanskrit for one-pointed focus (*ekagrata*). The app was called Focus until 2026-11-21; it was renamed because macOS already has a feature called Focus.

A Pomodoro timer. It runs one interval at a time and keeps the remaining time in view: in the menu bar on a Mac. This spec covers every edition; [Phones](#phones) lists where Android and iPhone differ.

Status: the macOS app has a first working build (see [../README.md](../README.md)); Android and iPhone are not started. Mockups live in [../design/](../design/).

## Platform

macOS first: macOS 14 or later, on Apple silicon and Intel. It is sandboxed and asks for no special permissions; see [release.md](release.md). It is a menu-bar app built with SwiftUI: a `MenuBarExtra` item with a panel, a short drop-down menu on right-click, a Settings window, and a small History window. It has no Dock icon unless a window is open.

## Look

Single **Aura (Prism Bento)** Liquid Glass design with **System**, **Light**, and **Dark** color modes in Settings → Appearance. Legacy multi-theme and timer-style settings decode cleanly back to Aura and the **Halo Circle** ring.

- **Palette & glass glow.** Pastel tomato red (`#E87461` / `#F59E8E`) for focus and pastel green (`#4EB987` / `#82DBB2`) for breaks over frosted platinum (Light) or deep obsidian graphite (Dark). Highlighted CTAs and active segmented chips use translucent tinted glass glow with high-contrast labels (no opaque white or clay buttons). Secondary icon actions use clear spherical/capsule glass lenses.
- **Halo Circle.** Spectral dual-ring halo countdown with a glowing progress bead across every surface (Panel, Break overlay, 44 pt right-click menu badge, and 54 pt heads-up countdown).
- **Typography & tiles.** Numbers dim their small part: seconds in the clock, and units like "min" and "h". Modular Prism Bento sub-cards hold Today / Next and History stats.
- **Full-screen break & swell wave.** The break screen blurs the real desktop behind a centered Aura card and enters/exits with an elastic 1.75 s layered swell wave (`BreakWave`) in pastel green on break start and pastel tomato red when focus resumes.
- **Surface structure.** The right-click drop-down is a themed panel that supports arrow keys, Return, Esc, and ⌘ shortcuts. Settings and History are each a frosted card with a 52 pt unified titlebar and translucent glassy overlay scrollbars.
- **Accessibility.** With Increase Contrast on (System Settings → Accessibility → Display), Aura switches automatically to its high-contrast accessibility palette. Reduce Transparency makes glass surfaces solid.
## The job

Start a stretch of work, get told when it ends, take the break, and see how many of those stretches you actually finished today.

## Intervals

Three kinds.

| Interval | Default |
|----------|---------|
| Focus | 25 minutes |
| Short break | 5 minutes |
| Long break | 15 minutes |

A long break arrives after four focus intervals. The counts and the lengths are settings. Changing them applies to the next interval, not the one already running.

## Menu bar

The item shows the time left, as `24:10`, and a small mark for which interval it is. A break looks different from focus, so a glance is enough.

Clicking it opens a small panel:

- Start, pause, and resume.
- Skip to the next interval.
- The name of the current interval, and how many focus intervals are done in this round.

Open at login is a switch in Settings, off until you turn it on. macOS lists Ekagra in System Settings → General → Login Items.

When an interval ends, a sound plays (it can be turned off). What happens next is described in "Breaks" below.

## Breaks

**Heads-up.** Ten seconds before a focus interval ends, a small glass card slides in under the menu-bar item. It reads "Break in 10 seconds" and counts down continuously, closing automatically once 2 seconds remain. While it is up you can press **+5 min** to push the break back, **Skip Break**, or dismiss it. It can be turned off.

**Full-screen break.** When focus ends, the break takes over the screen: a full-screen glass layer over every display, with the break dial in the middle. This is the default. You can switch to a normal notification instead in Settings.

- If **Start breaks automatically** is off (the default), the screen says "Time for a break" and waits. The choices are **Start Break**, **+5 min** (go back to work and get the break later), and **Skip Break**.
- If it is on, the break starts counting down right away. The choices are **Skip Break** and **End Break Early**.
- Esc hides the full screen. The break keeps running in the menu bar.
- The screen tells you how to get out, so it never feels like a lock. It doesn't block other apps.

**Break over.** When the break ends, the full screen says "Break's over" and offers **Start Focus**. If **Start focus automatically** is on, focus starts by itself after a 5-second countdown that you can cancel. Otherwise focus waits, so a break you are not taking does not eat the clock.

**Skips and delays.** A skipped break still counts the focus interval before it. Each **+5 min** adds 5 minutes of focus and is logged as focus time. You can delay the same break at most **twice in a row** (from the heads-up card or the full screen). After the second delay, +5 min is greyed out with "No more delays" and the break has to be started or skipped. The count resets once a break is taken or skipped.

**Settings** (under "Breaks"):
- Break alert: Full screen or Notification.
- Heads-up 10 seconds before: on or off.
- Start breaks automatically: on or off.
- Start focus automatically after a break: on or off.

**Build note.**
- The full screen is a borderless window on each display, at a high window level and joining all Spaces, holding SwiftUI content with the glass effect (or a full-screen blur on older macOS).
- The heads-up card is Ekagra's own small floating window, not a system notification, because system notifications can't be timed to count down cleanly until 2 seconds remain.
- The Notification break alert option uses `UNUserNotificationCenter`.

## Today

The panel shows focus intervals finished today, and the minutes those intervals added up to. A skipped interval does not count. A paused interval counts the time that actually ran.

The same numbers are kept for the last seven days, as a simple list of days. That history stays on your Macs.

## Sync and backup

Everything stays on the device unless you turn sync on. There is no Ekagra account or server. Settings → Sync offers:

- **Off** (default). Export and Import still work.
- **Folder.** Pick a folder, usually inside Google Drive, Dropbox, OneDrive or iCloud Drive; that app moves the files between devices. Each device keeps its own file in `Ekagra Sync/` and reads the others'. Ekagra syncs:
  - at launch
  - every 5 minutes
  - after each finished focus interval
  - a few seconds after a settings change
  - when you press Sync Now
- **iCloud**, planned for the App Store release. It uses your private CloudKit database and shows only in builds signed for it.
- **Export… / Import…** a backup file. Import offers "History and Settings" or "History Only". It adds the records this device doesn't have and reports how many were new.

What syncs:
- history: finished intervals with their date, length and label
- settings: interval lengths, rounds, auto-start, heads-up, sound on or off, theme, appearance and timer style

What each device keeps for itself:
- how it syncs
- its break alert
- its shortcuts, menu-bar display and alert sound
- the interval running right now

The status line shows Off, Syncing, "Synced 2 min ago with 1 other device", or an error.

The file format is in [../shared/sync-format.md](../shared/sync-format.md). Build note: folder sync uses a security-scoped bookmark of the folder you pick, and `NSFileCoordinator` for reads and writes.

## Phones

Android comes after the Mac; the iPhone app comes later. Each follows this spec, except:

- **No full-screen break.** A break is a notification, and the running timer is an ongoing notification (a Live Activity on iPhone). Break alert has no Full screen choice.
- **No menu bar or global shortcuts.** The timer lives in the app, its notification, and a widget.
- **Sync:** Folder (Android: a folder picked through the system file picker) and Export/Import, in the same file format. iCloud only on iPhone.

## Menu-bar drop-down

Clicking the item opens the panel. Right-click (or Control-click) opens a short menu instead, written the way the HIG asks for menus (title-style capitalization, no articles):

- Read-only lines: Today (focus intervals and minutes) and the sync status.
- Start / Pause / Resume, Skip Break (or Skip to Break), Restart Interval, Reset Cycle (when past the start of round 1), and Add 5 Minutes while a delay is still allowed. These show their global shortcuts, not ⌘ keys: ⌘P would clash with the standard Print.
- History… (⌘Y), Settings… (⌘,).
- Quit Ekagra (⌘Q).

## Keyboard shortcuts

Global shortcuts work while any app is in front. They use the system hot-key service, so Ekagra needs no Accessibility or Input Monitoring permission. Change them in Settings → Keyboard shortcuts.

| Action | Default |
|---|---|
| Start or pause | ⌃⌥Space |
| Show or hide the panel | ⌃⌥E |
| Skip to the next interval | ⌃⌥S |
| +5 min before the break | none |

- Click a shortcut, then press the new keys. A shortcut needs ⌘, ⌃ or ⌥ (F-keys may stand alone). Esc cancels, Delete removes it.
- Giving one action a combo another action already uses moves it.
- If another app already owns a combo, the row says so and the shortcut does nothing until you pick another.
- Inside the panel, Space starts or pauses.

## What it does not do

- A task list, a calendar, or a project board.
- Blocking other apps, or turning on Do Not Disturb for you. The full-screen break can always be dismissed with Esc or Skip.
- An account of its own, a server of its own (sync goes only through your own folder or iCloud), or a streak that scolds you for missing a day.
