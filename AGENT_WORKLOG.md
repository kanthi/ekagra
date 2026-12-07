# Ekagra (formerly Focus) — agent work log

## 2026-11-25 — `0.1.10 (10)`: Slower elastic Swell wave transition & simplified break card

### What was done
- **Slower, elastic Swell wave transition on break start & finish (`BreakOverlay.swift`):**
  - Extended wave duration from `0.95 s` to **`1.75 s`** with smooth ease-in-out launch and lush deceleration near the top (`BreakWave.waveFrontY`), plus a trailing secondary elastic echo ring and lingering upper-edge halo.
  - Added whole-card rubbery elasticity (`BreakWave.cardElastic`, anchored at `.bottom`): brief tactile anticipation squash -> upward swell stretch -> damped harmonic spring settle (`exp(-4.2 * u) * sin(...)`).
  - Added per-tier traveling wave displacement (`SwellTierModifier`) across Pill, Heading, TimerBlock, Controls, and Hint so each tier swells outward (`scaleX`/`scaleY`), lifts upward, blurs with vertical chromatic dispersion ghosts right on the passing wavefront crest, and recoils elastically into sharp focus via damped spring wake behind the wave.
- **Removed `Ends at` / `Then` (and break tile row) from the full-screen break card (`BreakOverlay.swift`, `ReadmeScreenshotsTests.swift`):**
  - Removed the two `FrostTile` cards (`Ends at` / `Then` during running break, `You focused` / `Delays left` when waiting, `Today` / `Next` when over) from `BreakView` so the break window stays minimal, calm, and fixed-height across state transitions.
  - Refreshed `docs/screenshots/aurora-{light,dark}-break*.jpg` to match.
- **Version bumped to `0.1.10` (build `10`):** updated `VERSION`, `apple/scripts/bundle.sh`, `android/app/build.gradle.kts`, and `README.md`.

### Verified
- `swift test`: **40/40** `EkagraCoreTests` + **5/5** `FolderIOSecurityTests` pass.
- `ReadmeScreenshotsTests`: refreshed break shots and visually confirmed `Ends at` / `Then` removed.
- `./scripts/install.sh`: built universal `x86_64 arm64` `0.1.10 (10)`, stopped `0.1.9 (9)`, installed `/Users/king/Applications/Ekagra.app`, and launched it (`PID 13989`, `0.1.10 (10)`).
- Nothing committed.

## 2026-11-25 — `0.1.9 (9)`: Redesigned "Glass" theme & Break Screen radial wave transition

### What was done
- **Redesigned Apple Glass and renamed it to "Glass" (`Settings.swift`, `Theme.swift`, `Components.swift`, `PanelView.swift`, `TimerGraphic.swift`, `AppDelegate.swift`, `Settings.kt`, `Windows.swift`):**
  - Renamed `ThemeID.appleGlass` to `ThemeID.glass` (`"Glass"`), with backward-compatible JSON decoding and `ekagra://theme/` parsing so saved settings and sync files with `"appleGlass"` decode cleanly to `.glass` (`ThemeIdSerializer` in Android `Settings.kt`).
  - Built the new studio-glass aesthetic (`Theme.glass`, `StudioGlassBackdrop`, `StudioGlassSurface`, `StudioGlassRim`) matching the attached reference shots:
    - Smoked frosted translucent cards (`BehindWindowBlur` + smoked tint gradient + diagonal studio reflection sheen + directional top-left/bottom-right specular hairline rim).
    - Frosted glass lens capsules for hovered menu rows, segmented tabs, pills, wells, and tiles; smoked pill toggles with white pearl knobs; crisp pure-white primary CTAs in Dark mode (obsidian in Light); and cobalt (`#4C8DFF` dark / `#2F6FED` light) & aqua-mint (`#5CE0C8` / `#169E85`) accents with a luminous white-rimmed `.ring` timer and tip bead.
- **Full-screen break start/finish radial wave transition (`BreakOverlay.swift`):**
  - Added `BreakWaveCardEffect` + `BreakBackdropPulse` (inspired by the PeekDesignn / Jakub Antalik wave transition) driven by `TimelineView(.animation(..., paused: !waveActive))` for `0.95 s` when a break opens/starts (`.waiting` / `.running` — cool emerald, cyan, violet iridescent wavefront) and when a break finishes (`.over` — warm amber, coral, magenta chromatic wavefront).
  - Expands radially from the bottom action buttons upward across the card, applies a localized masked blur along the advancing wavefront crest before snapping sharp in its wake, draws offset chromatic dispersion rings and specular filament, lingers a fading top-weighted border halo, and pulses the blurred desktop backdrop — while stopping the timeline automatically at idle (`0%` idle CPU) and falling back cleanly when `accessibilityDisplayShouldReduceMotion` is enabled.
- **Docs, screenshots, tests & version `0.1.9 (9)` (`VERSION`, `bundle.sh`, `build.gradle.kts`, `TimerEngineTests.swift`, `SharedFixtureTest.kt`, `README.md`, `docs/product.md`, `docs/release.md`, `apple/README.md`, `themes.sh`, `make.py`):**
  - Added `testLegacyAppleGlassDecodesAsGlass` and Android `SharedFixtureTest` coverage for `"appleGlass"` -> `GLASS`.
  - Refreshed README Settings and 7-theme Light/Dark gallery strips (`themes-light.jpg`, `themes-dark.jpg`) showing the new `Glass` theme.

### Verified
- `swift test`: **40/40** `EkagraCoreTests` pass.
- `swift test --filter FolderIOSecurityTests`: **5/5** pass.
- Off-screen `ThemeBoardTests` (`glass` light & dark) & `ReadmeScreenshotsTests`: rendered and visually inspected.
- `./gradlew :core:test`: **BUILD SUCCESSFUL** (all Android shared core & archive tests pass).
- `./scripts/install.sh`: built universal `x86_64 arm64` `0.1.9 (9)`, stopped `0.1.8 (8)`, installed `/Users/king/Applications/Ekagra.app`, and launched it (`PID 12776`, `0.1.9 (9)`).
- Nothing committed.

## 2026-11-25 — Updated README with latest Aurora Glass screens & confirmed Aurora default

### What was done
- **Confirmed Aurora Glass as the default theme everywhere:**
  - Verified `EkagraSettings.theme = .aurora` (`Settings.swift`), `LookStore` / `Theme` (`Theme.swift`), and `Settings.kt` (`ThemeId.AURORA`) already default to Aurora Glass (covered by `testThemeDefaultsAndTimerFallback`).
  - Updated remaining Porcelain defaults in snapshot/screenshot tooling (`ThemeBoardTests.swift`, `docs/screenshots/make.py`, `apple/README.md`) to default to `aurora`.
- **Generated latest README screenshots (`ReadmeScreenshotsTests.swift`, `Components.swift`, `Windows.swift`, `docs/screenshots/`):**
  - Made `ThemeCard` honor `@Environment(\.porcelainBackdrop)` so off-screen snapshot renders cleanly skip `BehindWindowBlur` / live `glassEffect` with zero runtime change in the live app.
  - Added `ReadmeScreenshotsTests` (`EKAGRA_README_SHOTS_DIR`) rendering 18 Retina JPEG screenshots built from the real `0.1.8` SwiftUI components over a blurred scenic backdrop:
    - **Aurora Glass** (Light & Dark): Panel, Right-click Menu, Heads-up, Full-screen Break (card + full screen), Settings (52 pt unified titlebar, 7 timer styles, glassy overlay scrollbar), History — Week, and History — Month (30-day heatmap).
    - **All 7 themes gallery** (`themes-light.jpg`, `themes-dark.jpg`): updated simplified panels with matching orb-glass Pause/Start controls across Aurora Glass, Apple Glass, Ink, Midnight, Forest, Porcelain, and High Contrast.
  - Removed 14 stale `porcelain-*.jpg` screenshots from `docs/screenshots/`.
- **Updated docs (`README.md`, `docs/product.md`, `apple/README.md`):**
  - Refreshed `README.md` hero images, Screens table (now featuring Aurora Glass + both History Week and Month heatmap views), Themes gallery, `0.1.8` feature summary (3-state icon, one-click toggle, unified Apple Glass, detailed History), and build/install/screenshot commands.
  - Updated `docs/product.md` to match Apple Glass's unified window/menu layout.

### Verified
- `EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests`: rendered all 18 screenshots cleanly in 0.57 s; visually verified Panel, Menu, Heads-up, Break, Settings, History (Week & Month), and 7-theme Light/Dark strips.
- `swift test` (**39/39** `EkagraCoreTests`) and `FolderIOSecurityTests` (**5/5**): all pass.
- Committed and pushed to `origin/main`.

## 2026-11-25 — `0.1.8 (8)`: menu-bar click toggle, detailed History window, button sizing, and scroll/cutoff fixes

### What was done
- **One-click open / one-click close menu-bar toggle (`StatusItemController.swift`):**
  - Switched the status-bar button to `sendAction(on: [.leftMouseDown, .rightMouseDown])` and added `statusButtonScreenRect`, `cursorOverStatusButton`, `lastClosedUptime` / `lastClosedKind`, and `FloatingPanel.shouldIgnoreResignKey`.
  - Global click monitor and `FloatingPanel.resignKey()` now ignore clicks on the status-bar button, and a 0.25 s debounce guard prevents a close click from immediately reopening the panel.
- **Detailed, theme-native History window (`History.swift`, `HistoryStore.swift`, `AppModel.swift`, `TimerGraphic.swift`, `Windows.swift`, `Components.swift`, `TimerEngineTests.swift`):**
  - Extended `FocusEntry` with `start` and `label`; added `HourStat`, `MonthStat`, `StreakInfo`, `AllTimeSummary`, and `HistoryMath` calculations (`hourly`, `todaySessions`, `lastMonths`, `streaks`, `allTimeSummary`) + unit test `testHourlyMonthlyStreaksAndAllTimeSummary`.
  - Added `HistoryStore.allEntries()` and on-demand `AppModel.reloadDetailedHistory()` (tracks `isHistoryOpen`).
  - Rebuilt `HistoryView` with four persisted tabs (`Today`, `Week`, `Month`, `All`) styled natively per theme (dot vs. bar chart modes, Porcelain pastel capsules/cells, High Contrast borders, glow/glass accents):
    - **Today:** 24-hour interactive `TodayHourlyChart`, focus intervals & streak tiles, and today's session list.
    - **Week:** interactive `WeekChart` with hover tooltip, week-over-week trend pill, and 2×2 compact `FrostTile` stats (focus intervals, best day, active-day average, streak).
    - **Month:** 30-day Mon–Sun `MonthHeatmap` with hover details, intensity legend, and 2×2 stats.
    - **All:** 6-month interactive `SixMonthChart` and lifetime totals/best day/best streak.
  - **Fixed bottom info cutoff in History:** wrapped `HistoryView` in a scrollable, resizable window (`580 × 740`, `520×520`…`720×1000`) with a fresh autosave key (`EkagraHistoryWindowV2`) so the old `540 × 520` frame isn't restored, added `compact` sizing on `FrostTile`/`TileText`, and switched the sync/note footer to a single wrapping `Text`.
- **Fixed Settings button truncation & titlebar scroll bleed (`Components.swift`, `PanelView.swift`, `Windows.swift`, `ThemeBoardTests.swift`):**
  - Added `iconOnly: Bool = false` to `ThemeButtonStyle` / `.themedButton` / `.themed` so only icon-only buttons (the Forward skip button) get fixed `h + 8` width / circular Porcelain `Orb`; inline text buttons (`Export…`, `Import…`, `Choose…`, `Sync Now`, `Open Login Items…`) now auto-size cleanly with horizontal padding instead of truncating (`Exp...` / `Imp...`).
  - Added `UnifiedToolbarDelegate` (`[.flexibleSpace]`), `.clipped()`, and macOS 26+ `.scrollEdgeEffectHidden(true, for: .top)` on both Settings and History `ScrollView`s so scrolled rows clip cleanly at the 1 pt divider (`y = 53 pt`) and never bleed behind the Close button or title. Removed deprecated `showsBaselineSeparator`.
- **Version bumped to `0.1.8` (build `8`):** updated `VERSION`, `apple/scripts/bundle.sh`, and `android/app/build.gradle.kts`.

### Verified
- `swift test`: **39/39** `EkagraCoreTests` + **5/5** `FolderIOSecurityTests` pass.
- Off-screen `ThemeBoardTests` render (`porcelain`, `appleGlass`, `aurora` light & dark): passes in 0.69 s.
- `./scripts/install.sh`: built universal `x86_64 arm64` `0.1.8 (8)`, stopped `0.1.7 (7)`, installed to `/Users/king/Applications/Ekagra.app`, and launched (`CFBundleShortVersionString = 0.1.8`, `CFBundleVersion = 8`).
- Committed and pushed to `origin/main`.

## 2026-11-25 — Simplified menu-bar panel, matching Start/Pause style, and 3-state colored menu-bar icon

### What was done
- **Simplified menu-bar panel (`PanelView.swift`, `Components.swift`, `Porcelain.swift`, `StatusItemController.swift`, `ThemeBoardTests.swift`):**
  - Removed the `"What is this stretch for?"` text field and the **Today** / **Next** tile row from `PanelView`.
  - Kept the Start/Pause button's original full-width 44 pt size while restyling it with a new `.orbGlass(accent)` button kind (`PorcelainPillOrb` in Porcelain — a full-width pastel glass capsule inside a white bezel socket matching the Forward orb — and matching `.glass` material across all other themes including Apple Glass).
- **Three-state menu-bar icon colors (`Glyph.swift`, `StatusItemController.swift`, `FolderIOSecurityTests.swift`):**
  - **Idle / paused / done:** unchanged monochrome macOS template (`isTemplate = true`).
  - **Focus running:** adaptive monochrome outer ring (`NSAppearance.currentDrawing()`) with a subtle pastel tomato red center wedge (`#DE6E5E` light / `#F08575` dark) in both `glyphAndTime` and `glyphOnly` modes.
  - **Break running:** adaptive monochrome open outer ring with a subtle pastel green center (`#5CB885` light / `#7DD6A3` dark) in both `glyphAndTime` and `glyphOnly` modes.

- **Removed Water and Sunrise timer styles (`Settings.swift`, `TimerGraphic.swift`, `Theme.swift`, `TimerEngineTests.swift`, `README.md`, `docs/product.md`):**
  - Removed `.water` and `.sunrise` from `TimerStyle` and deleted `water(_:_:)` and `sunrise(_:_:)` from `TimerDraw`. Seven timer styles remain: Dots, Ring, Bar, Quiet dots, Leaves, Dial, and Blocks. (Leaves kept as-is per user decision.)
  - Added `testRemovedTimerStylesFallBackToDefault` confirming saved `"water"` / `"sunrise"` values decode leniently to `nil` (theme default).
- **Unified Apple Glass UI & transparent glassy scrollbar (`Windows.swift`, `StatusItemController.swift`, `Components.swift`, `Theme.swift`, `PanelView.swift`, `HeadsUp.swift`, `HotKeys.swift`):**
  - Removed the separate `nativeWindows` / `NSTabViewController` Settings / `NativeHistoryView` / system `NSMenu` and `.native` control-size branches so selecting **Apple Glass** keeps the exact same consistent Settings, History, Panel, and right-click Menu UI, restyling live in place with Liquid Glass (`glassEffect`) and system colors without closing or swapping windows.
  - Added `GlassScroller` + `GlassScrollConfigurator` to `SettingsView`'s `ScrollView`: keeps the scroller track 100% transparent (`scrollerStyle = .overlay`, observing `NSScroller.preferredScrollerStyleDidChangeNotification` so macOS "Always show scroll bars" never paints an opaque gutter) and draws a slim translucent frosted-glass capsule thumb with hairline rim that adapts to `t.lightText` and brightens on hover.

- **macOS HIG window, close button, titlebar, and menu-bar fixes (`Windows.swift`, `AppDelegate.swift`, `Components.swift`, `StatusItemController.swift`, `BreakOverlay.swift`, `HeadsUp.swift`, `docs/release.md`):**
  - Attached a transparent `.unified` `NSToolbar` (`titlebarSeparatorStyle = .none`, `showsBaselineSeparator = false`) to Settings and History windows so Close / Minimize / Zoom traffic lights sit at Apple's official concentric inset (~20 pt, centered in a 52 pt titlebar) instead of crowding the rounded top-left corner.
  - Added a fixed 52 pt `WindowTitleHeader` above the Settings `ScrollView` and History content so the centered window title aligns horizontally with the traffic lights and scrolled content never slides underneath the Close button.
  - Sized Settings to `580 × 680` (clamped to screen height, vertically resizable `540×480`…`640×1000`, Minimize & Zoom dimmed) and History to `540 × 520` (Zoom dimmed), with `setFrameAutosaveName` so both remember their position.
  - Installed a standard macOS `NSApp.mainMenu` (`Ekagra`, `Edit`, `Window` + `NSApp.windowsMenu`) so `⌘,`, `⌘Y`, `⌘W`, `⌘M`, `⌘H`, `⌘Q`, and Edit shortcuts (`⌘Z`/`⌘X`/`⌘C`/`⌘V`/`⌘A`) work natively whenever Settings or History is open.
  - Made `FloatingPanel` dismiss cleanly on `resignKey()` (e.g. `⌘Tab` away), added 16 pt inset grouped-form dividers in `WellRow`, tightened Settings chip copy (`System`, `Default`), and respected `accessibilityDisplayShouldReduceMotion` in `BreakOverlay` and `HeadsUp`.

- **Release versioning starting at `0.1.7` & host install script (`VERSION`, `bundle.sh`, `notarize.sh`, `install.sh`, `Windows.swift`, `android/app/build.gradle.kts`):**
  - Added root `VERSION` file (`0.1.7`) read by `bundle.sh` (with `BUILD` defaulting to `7`), versioned notarized zip output as `build/Ekagra-<VERSION>.zip`, displayed `Ekagra <version> (<build>)` in the Settings footer, and updated Android `versionName = "0.1.7"` / `versionCode = 7`.
  - Added `apple/scripts/install.sh` for the user's standing release workflow: builds the release (unless `SKIP_BUILD=1`), stops any running `Ekagra`, installs `build/Ekagra.app` to `~/Applications/Ekagra.app`, and launches it. (`bundle.sh` stays build-only for VM scripts.)
  - **User standing instruction:** For every future release, bump version (starting from `0.1.7`), stop existing running Ekagra, install latest release to `~/Applications/Ekagra.app`, and start the app.

### Verified
- `swift test`: **38/38** `EkagraCoreTests` + **5/5** `FolderIOSecurityTests` pass.
- Off-screen `ThemeBoardTests` render (`appleGlass`, `porcelain`, `aurora` light & dark): passes in 0.74 s.
- `./scripts/bundle.sh`: universal `x86_64 arm64` `apple/build/Ekagra.app` (`0.1.7 (7)`) rebuilt and passed `codesign --verify --strict --deep`.
- `./scripts/install.sh`: stopped any prior instance, installed `/Users/king/Applications/Ekagra.app` (`0.1.7 (7)`), and launched it.
- Nothing committed.

## 2026-11-24 — Combined performance and security code audit & fixes

### What was done
- Audited `HEAD` (`ca46fbe`) across `apple/Sources/EkagraCore/`, `apple/Sources/Ekagra/`, `apple/Resources/`, `apple/scripts/`, `android/`, `shared/`, and `demo/`, then implemented fixes for all 7 security findings and all 6 performance findings.

### Security fixes
- **Archive & History bounds (`Archive.swift`, `History.swift`, `Archive.kt`):**
  - Made `HistoryRecord.key`, `HistoryMath.lastDays`, and `HistoryMath.clock` non-trapping on `NaN`, `±Infinity`, or huge `TimeInterval` values.
  - Bounded `ArchiveMerge.newRecords` (both Swift and Kotlin) to finite `seconds` in `(0, 86_400]`, epoch `[1970, 2100]`, `label` ≤ 500 chars, and max 100,000 records per merge.
  - Rejected `format < 1` in both Swift and Kotlin decoders (`ReadError.notEkagra`).
  - Ignored peer `settingsChangedAt` further than 5 minutes in the future (`maxFutureSkew = 300`) and clamped accepted timestamps to `now` so a skewed or tampered peer file cannot lock shared settings.
- **Sync file safety & TOCTOU cancellation (`Sync.swift`, `HistoryStore.swift`):**
  - Added `FolderIO.maxFileBytes` (25 MB), symlink rejection (for both the sync directory and peer files), regular-file verification, and bounded `FileHandle.read(upToCount: maxBytes + 1)`.
  - Sanitized both `device.name` and `device.id` in `FolderIO.fileName(for:)`.
  - Stored and cancelled `syncTask` and `pending` work items with a `syncGeneration` counter, rechecking `method == .folder && folderURL == folder && !Task.isCancelled` after every `await`.
  - Exposed `HistoryStore.isAvailable` (`container != nil`) and refused to sync/export/import if SwiftData failed to open (preventing empty-history overwrites).
- **Compile-time test-hook gating (`System.swift`, `main.swift`, `AppDelegate.swift`, `HistoryStore.swift`, `bundle.sh`, `deploy.sh`):**
  - Gated `TestHooks`, `handleURL`, `EKAGRA_SECONDS_PER_MINUTE`, `EKAGRA_AUTOSTART`, and `CFBundleURLTypes` (`ekagra://`) behind `-DEKAGRA_TEST_HOOKS` (`ENABLE_TEST_HOOKS=1` in `bundle.sh`, automatically set by `deploy.sh` and refused whenever `SIGN_IDENTITY` is set).
  - Hardened `EKAGRA_SUPPORT_DIR` to reject `.`, `..`, empty, and slash-containing names.
- **Release, VM, and Android hardening (`notarize.sh`, `bundle.sh`, `tart/*.sh`, `demo/package.json`, `AndroidManifest.xml`):**
  - `notarize.sh` now requires and verifies `TeamIdentifier=$TEAM_ID` and runs `codesign --verify --strict --deep`.
  - `bundle.sh` validates `VERSION` and `BUILD`; `tart/up.sh` pins `vncdotool==1.4.2` and creates/removes `askpass.sh` under `umask 077` (`chmod 700`); `deploy.sh`, `perf.sh`, `suite.sh`, and `themes.sh` validate/quote arguments before remote `vmssh`.
  - Pinned `puppeteer-core` to `23.11.1` in `demo/package.json`; set `android:allowBackup="false"` in `AndroidManifest.xml`.

### Performance fixes
- **Canvas & Porcelain rendering (`TimerGraphic.swift`, `Porcelain.swift`, `PanelView.swift`, `Components.swift`):**
  - Split `porcelainRing` into a static `PorcelainRingBackdrop` (`Equatable`, never redrawn on clock ticks) and a lightweight `porcelainRingArc` overlay.
  - Conformed `TimerGraphic` to `Equatable` with per-style quantization steps (`.equatable()` in `TimerBlock` and `MenuView`) so discrete styles skip ~90–97% of redundant ticks.
  - Batched `dots()` into opacity buckets (~12 `fill` calls instead of 350–550/tick) and hoisted `leaf` path allocation out of the nested loop in `leaves()`.
  - Replaced `Porcelain.mix` `NSColor` color-space bridging with value-type `Color.resolve(in:)` sRGB math and removed sub-pixel stroke `.blur()` passes in Porcelain controls.
  - Converted `ThemeCard.body` and `ThemeButtonStyle.makeBody` to `@ViewBuilder`, removing `AnyView` type erasure.
- **Main-thread sync/archive I/O (`Archive.swift`, `Archive.kt`, `HistoryStore.swift`, `Sync.swift`):**
  - Single-pass JSON decode in `EkagraArchive.decode` (both Swift and Kotlin).
  - Single SwiftData fetch per sync/export/import (`insertAndFetchAll`, `insertPrevalidated`, single `archive()` capture), off-main-actor JSON encoding/decoding in `Task.detached`, skipping this Mac's own sync file, and peer archive caching by `(mtime, size)`.
- **Timers, lifecycles, and small allocations (`AppModel.swift`, `BreakOverlay.swift`, `HeadsUp.swift`, `Notifier.swift`, `StatusItemController.swift`, `Glyph.swift`, `HotKeys.swift`, `Windows.swift`):**
  - Removed the 30 s idle timer in `AppModel.retime()` (0 wake-ups when idle/paused) and added an `.NSCalendarDayChanged` observer so `Today` actually rolls over at midnight.
  - Reused static `JSONEncoder` in `AppModel`, static `RelativeDateTimeFormatter` and `tolerance = 30` in `SyncController`, and static `titleFont` in `StatusItemController`.
  - Scoped `BreakView` ticks to `Ticking` (instead of observing `clock` at root), read `"Ends at"` directly from `engine.phase`, and updated overlay blur appearance on `LookStore` changes.
  - Removed the throwaway `NSHostingController` sizing pass in `HeadsUpController.show()` and cancelled `hideWork` in `hide()`.
  - Switched `Notifier` from 1 Hz `clock.$now` to `model.objectWillChange`.
  - Isolated `Glyph` to `@MainActor` with clamped fraction keys; coordinated single active `ShortcutRecorder` in `HotKeys`; cleared `paneObserver` on Settings close in `WindowManager`.
  - Updated `WindowManager` (`Windows.swift`) to switch `NSApp.setActivationPolicy(.regular)` while Settings or History is open (showing the Dock icon) and back to `.accessory` once both close (hiding the Dock icon while staying in the menu bar).

### Verified (no app launched on host)
- `cd apple && swift test`: **37/37** `EkagraCoreTests` pass + **4/4** new `FolderIOSecurityTests` pass (`Tests/EkagraSnapshots/FolderIOSecurityTests.swift`).
- `swift build -Xswiftc -DEKAGRA_TEST_HOOKS`: builds cleanly.
- Off-screen snapshot render (`ThemeBoardTests` for `aurora`, `forest`, `porcelain` light & dark): passes in 0.85 s.
- `cd apple && ./scripts/bundle.sh`: universal `arm64 + x86_64` release build succeeds, `plutil -lint` and `codesign --verify --strict --deep` pass, release `Info.plist` omits `ekagra://`, and `ENABLE_TEST_HOOKS=1 SIGN_IDENTITY=...` is refused as expected.
- `sh -n` passes on all 7 modified shell scripts.
- `cd android && ./gradlew :core:test`: **BUILD SUCCESSFUL** (all tests including 3 new security tests pass).

### Next steps
- Optionally run `apple/scripts/tart/deploy.sh 60` + `apple/scripts/tart/perf.sh` in the tart VM to measure the new idle/active CPU numbers and visually inspect Porcelain after the sub-pixel blur cleanup.
- Nothing committed.

## 2026-11-24 — Liquid Glass app icon (Icon Composer) and new icon options

The task asked for the macOS app icon variants that Apple's current HIG requires. The user also asked for more new app icon options.

### Apple's guidance (HIG "App icons", updated 2026-10-28, and "Creating your app icon using Icon Composer")
- macOS icons are layered Icon Composer (`.icon`) files.
  - The canvas is a 1024×1024 px square with no mask. The system applies the rounded-rect mask, so there's no squircle, drop shadow or 824 px margin any more.
  - There's a background fill plus foreground layers, in at most 4 groups.
  - Draw flat shapes with clear edges. The system adds specular highlights, refraction, translucency and shadows, so don't bake in blur or glow.
- The appearances are default, dark, clear light, clear dark, tinted light and tinted dark. In `icon.json`, overrides are `*-specializations` keyed `"appearance": "dark"` or `"tinted"` (mono). Clear and tinted come from mono.
- From a `.icon`, Xcode or `actool` generates the flat images that older macOS shows.

### Done
- **`design/tools/make_icon_composer.py`** (new) writes `apple/Resources/AppIcon.icon`: the existing glass-dial design rebuilt as layers.
  - It has 4 groups, back to front:
    - Haze: the PNG coral/lilac/sky glow, with a dark version; hidden in tinted.
    - Dial: the glass disc, plus ticks and groove with glass off.
    - Arc: coral, with translucency off so it stays saturated.
    - Knob: a glass knob and the coral pointer.
  - The background fill is a gradient with a dark override. Tinted overrides make the arc and pointer white.
  - Strokes are drawn as filled outlines (`band()`, `ring()`). A stroked open arc picked up a specular line along its chord in the flat pre-26 render.
  - `--render` uses Apple's `ictool` (inside Icon Composer.app) to draw all six appearances to `design/icons/appicon-appearances.png`.
- **`apple/scripts/bundle.sh`** compiles the `.icon` with `xcrun actool`:
  - The result goes into `Contents/Resources`: `Assets.car` plus `AppIcon.icns`. Info.plist gains `CFBundleIconName`.
  - actool needs absolute paths: relative ones resolved against another folder.
  - If actool fails (Xcode before 26), the script falls back to the flat `Resources/AppIcon.icns` and drops `CFBundleIconName`.
  - `Resources/AppIcon.icns` and `AppIcon-1024.png` are unchanged. They are the same design, made by `make_appicon.sh`.
- **New icon options.** There are six alternative directions as real `.icon` packages in `design/icon-options/`, with a review sheet at `design/icon-options/options-sheet.png` (Default / Dark / Tinted dark / Clear light, current icon first):
  - **Bindu**: three glass rings closing on one coral dot.
  - **Diya**: a steady lamp flame.
  - **Lotus ring**: eight petals as the timer, five lit.
  - **Lakshya**: an arrow in a glass target.
  - **Porcelain bead**: the Porcelain theme's pill groove and glass bead.
  - **Break dawn**: a sun on the horizon, with rays for the minutes left.
- Docs: `apple/README.md` has a new "App icon" section (structure, how to regenerate, how to check, how to swap in an option) and updated Layout rows. The root README's `design/` row mentions `icon-options/`.

### Checked (static only; the app was not launched, and the VM was not used because another session holds it)
- `bundle.sh` builds, and `codesign --verify --strict --deep` passes.
- `assetutil --info` on `Assets.car` shows:
  - an `IconImageStack` for `NSAppearanceNameAqua`, `NSAppearanceNameDarkAqua` and `ISAppearanceTintable`;
  - the vector layers and haze images;
  - flat icon images 32–1024 px at @2x and 1024 at @1x (minimum macOS 14).
- The bundled `AppIcon.icns` holds 16, 32, 128 and 256 px. That is what actool writes; macOS 11+ reads the icon from `Assets.car`.
- `NSWorkspace.icon(forFile:)` on the built `.app` reads the bundle without launching it. It draws the new icon with the system mask and margin, and the arc no longer has the chord line.
- Not checked: the Dock, Finder and Launchpad in the VM, and the icon on a real macOS 14/15 system.

### Decision (from the user)
- **Keep the glass dial.** It ships as `apple/Resources/AppIcon.icon`.
- **Keep every version in the repo for the future:** the six `.icon` options, the older glass/frost/instrument SVGs, and the first classic/skeuo sets in `icon/`. They are indexed in `design/icon-options/README.md`. None of them ship.

### Next steps
- Look at the icon in the VM's Dock and Finder in light, dark and tinted once the VM is free.
- Optionally refresh the flat `Resources/AppIcon.icns` from the new rendering.
- Nothing committed.

## 2026-11-23 — Security audit (run-1)

### What was done
- Ran a full `security-audit` pass with Cloudflare's skill, installed at `~/.claude/skills/security-audit`. It reviewed `6bb390c` across the whole repo using the `standard` profile.
- The process:
  - 3 waves of hunters covering 22 coverage units
  - a gap check after the last wave, then a separate final gap check, both clean
  - an independent verifier for each candidate
  - a fresh reviewer for each final record
- The audit was **read-only and ran no code.** No target code was built or run: the host can't enforce a memory limit, and the app must not run on the host or in the VM for this audit. No repository files changed except this entry.
- The run output is outside the repo, at `~/security-audit-skill/ekagra/run-1/`:
  - `REPORT.md`
  - `NEEDS-VALIDATION.md`
  - `FINDINGS-DETAIL.md`
  - `findings.json`
  - `coverage-ledger.json`

### Result
- **No confirmed findings.**
- Three leads need validation (no severity). All three come from trusting the files in the sync folder:
  1. A huge history `seconds` value in a sync or import file overflows an Int conversion. The app crashes, and keeps crashing at every launch once the rows are stored (`Archive.swift:36/101`, `History.swift:39`).
  2. A far-future `settingsChangedAt` in a peer file locks the shared settings and reverts local edits on every Mac (`Archive.swift:114`, `Sync.swift:165`).
  3. A sync already in progress still merges from and writes to the old folder after sync is turned off or the folder is changed (`Sync.swift:150-170`).
- About 25 hardening notes, listed in REPORT.md §6. Examples:
  - compile the test hooks out of release builds
  - cap the size of sync files
  - pin the TeamIdentifier in `notarize.sh`
  - quote arguments in the tart scripts
  - pin the pip/npm installs

### Next steps
- Check each lead in the tart VM using the plans in `NEEDS-VALIDATION.md`, or apply the fixes:
  - bound `seconds` and use non-trapping conversions
  - clamp future timestamps
  - cancel the sync Task and recheck the folder after the await

## 2026-11-23 — Performance pass

The user asked to improve performance. Measured first in the VM with the new `apple/scripts/tart/perf.sh`, which runs `top` over 10 s per state at real speed.

**Cause.** The model ticked 4 times a second and published `now` through `objectWillChange`, so every view watching `AppModel` was rebuilt on every tick. That included Settings, History and the whole panel, even after they were closed: closed windows, the panel and the heads-up card were only hidden, so they stayed alive and kept updating. The menu-bar item read `now` in the `$now` sink, which fires before the value is stored, so it was always one tick behind.

**Changes:**
- `AppModel.Clock` is the only thing that publishes per tick. `now` is a plain property that feeds it. `Ticking { }` (Components.swift) wraps only the parts that show time: the panel's timer block and the menu's clock and strip. `BreakView` and `HeadsUpView` observe the clock directly, since they exist only while shown. The status item and Notifier subscribe to `clock.$now`.
- The tick is a one-shot timer aligned to the moment the shown second changes (the clock rounds up, so it fires 5 ms after the remaining time crosses a whole second), with 50 ms tolerance. That is 1 wake-up a second instead of 4. The auto-start countdown ticks every 1 s. Idle stays at 30 s.
- The status item uses the time the clock sink carries, and only sets the image and the accessibility label when they change.
- Closing frees views instead of hiding them: the panel (`closePanel`), Settings and History (`releaseOnClose` in WindowManager), break windows (`close()` after the fade) and the heads-up card (after its fade-out).

**Results in the VM, CPU %** (before → after, Aurora / Porcelain):
- focus, all closed: 0.6 / 0.5 → 0.1 / 0.2
- panel open: 1.5 / 1.6 → 0.6 / 0.4
- Settings open: 3.6 / 3.3 → 0.2 / 0.3
- History open: 3.9 / 5.2 → 0.1 / 0.2
- break screen running: 5.8 / 4.9 → 0.6 / 0.8
- break hidden: 4.0 / 4.5 → 0.2 / 0.1

Peak memory 53 / 73 MB → 38 / 50 MB. Idle is 0 either way. (perf.sh's idle-wakeup column looks cumulative; don't compare it.)

**Checked in the VM:** the menu-bar clock and the panel clock step every second; the panel, Settings and History reopen after close; the heads-up shows again. `swift test`: 33 pass. The VM is stopped. Not committed.

**Also this session:** the user asked for Cloudflare's security-audit skill (github.com/cloudflare/security-audit-skill). It is installed for the user account at `~/.claude/skills/security-audit`, copied with `gh` at a pinned commit (recorded in SOURCE.txt), not with `npx skills`. It was read first: its validators only read files. The audit itself has not run yet.

## 2026-11-23 — README with screenshots, History fix, first commit

The user asked to commit everything with an up-to-date README that has app shots and explanations.

- **Bug found in the VM and fixed:** in Porcelain, every glyph in the History window was drawn upside down (the layout was right). The cause was the glass's iridescent sheen using `.blendMode(.multiply/.screen)`, which makes macOS render the group offscreen. Settings was unaffected because its content sits in a scroll view. The sheen is now plain opacity (0.07 light / 0.03 dark), in `Porcelain.swift`. Checked in the VM in light and dark.
- **Screenshots:** fresh `themes.sh` runs for Porcelain, Forest and High Contrast (`themes-20261123-081441`, `-081616`), plus the light run from 2026-11-22 for the other themes. `docs/screenshots/make.py` crops them into `docs/screenshots/`: Porcelain light and dark (panel, menu, heads-up, break, Settings, History, full break screen) and one strip per mode with every theme's panel. Crop boxes are in 1600×1000 screen points, scaled to the shot.
- **README rewritten:** what the app does, a screens table (light/dark), a themes gallery and table, editions, layout, build/test/VM commands, privacy.
- `design/porcelain/` renders refreshed after the sheen change. `swift test`: 33 pass.
- `design/porcelain/compare-closeups.png` is git-ignored: it holds crops of the third-party reference shots.
- tart's log now ends the VNC address with "...". `env.sh` strips it (see the previous entry).
- The VM is stopped.
- First commit made on `main` at the user's request, and pushed to the private repo `github.com/kanthi/ekagra` (it was empty before). The worklog note is left uncommitted.

## 2026-11-22 (night) — Porcelain VM check started

- The user asked for a VM test of Porcelain with the windows opened for them. `up.sh --window` booted `ekagra-test` in a window on the host, and `deploy.sh 60` built the app and launched it in the VM at real speed.
- Fix: tart's run log now ends the VNC address with "...", which broke `vnc()` in `scripts/tart/env.sh` (port parse error). The URL now has its trailing dots stripped.
- The theme, appearance and Settings/panel links were sent while the VM was at its lock screen. The user has to unlock the VM (the agent doesn't type the VM password). Then switch to Porcelain light, open Settings and the panel, and screenshot light and dark.
- The user had no VM password (an agent created the account with tart). `down.sh` then `up.sh --window` restarted the VM; it logs in automatically, so no password was needed. Redeployed (`deploy.sh 60`). Porcelain is set to light, with Settings and the panel left open in the VM window for the user. Shot: `apple/build/vm-tools/shots/porcelain-222530/2-light-panel.png`.
- First look at the real glass: the panel's frosted slab picks up the desktop behind it, and the cards, the Start pill and the skip orb read as in the renders. The Settings window background looks nearly opaque. That may be fine (it's a normal window), but check it with the user.
- Dark mode shown on the user's request (`ekagra://appearance/dark`), shot `3-dark-check.png`. It works across Settings and the panel. The dark panel glass is a dense slate, with only a faint warm tint from the wallpaper coming through, so it reads less glassy than light. The ring arc is a muted copper. Settings dark is opaque like light. Both windows are left open in dark in the VM.
- The user asked to see all themes; `themes.sh` started, then the user said stop. It was stopped partway through dark mode, after Midnight. Partial shots are in `apple/build/vm-tools/shots/themes-*`. The contact-sheet script was written to the session scratchpad and never run. The VM is still running, and the app is left on whatever theme the pass reached.
- Nothing committed.

## 2026-11-22 (late night, v4) — Porcelain background is frosted glass

The user said "background is nothing like original reference, background also needs to be glass like". I sampled the reference:
- The backdrop is a diagonal gradient from FFFFFF at the top left to E3E8EC at the bottom right.
- The slab is milky frosted glass with very round corners and no outline. It has a soft light edge at the top left, faint shade at the bottom right, a faint iridescent sheen when contrast-stretched, and a wide faint shadow.

Changes:
- New `PorcelainGlass` in `Porcelain.swift`, used by `porcelainCard`:
  - `BehindWindowBlur`, so the desktop shows through.
  - A milky diagonal gradient (FFFFFF → F5F7F9 → E8EDF1, about 74% over the blur; dark 3B424C → 1E2229 at 80%).
  - A faint pink/mint/sky/lilac angular sheen.
  - A blurred inner light (top left) and shade (bottom right).
  - An edge stroke that is bright at the top left and fades out.
  - Reduce Transparency makes it opaque.
- A new environment value `porcelainBackdrop` (default true) turns off the window blur. Snapshot tests set it to false, because off-screen renders have no window.
- Porcelain `t.radius` changes from 34 to 44 for rounder slabs.
- Snapshot boards use the reference's diagonal backdrop (`PorcelainBackdrop` in the test file).

Status:
- `swift test` passes all 33 tests.
- Renders in `design/porcelain/` are updated.
- Not run in the VM. The real blur over a desktop is only visible there.
- Nothing is committed.

## 2026-11-22 (late night, later) — Porcelain v3: softer, closer to the reference

The user said v2 still read too hard ("the original is very subtle not this hard"). Close-up crops of the reference next to the renders are saved in `design/porcelain/compare-closeups.png`. They showed four things:
- the reference's rims are soft and directional;
- my orbs had uniform saturated rings plus outlines;
- the Send button had a double steel ring;
- the pills had a dark contact line.

Changes, all in `Porcelain.swift` unless noted:
- **Pills:**
  - Lighter edges: top E6EAED, side C3C8CB, bottom D6DBDF.
  - The 1 px contact shadow is gone.
  - The white inner band is wider and blurred.
  - Shadow opacity drops from 0.17 to 0.12.
- **Orbs:**
  - The rim is tinted only down the sides (a leading→trailing gradient fading to 15%), slightly blurred, with a white catch-light along the bottom.
  - The grey outline is gone, and the white ring is thinner.
  - Lighter shadow.
- **Send/primary face:**
  - One steel rim (6C8B9F → 7F9BAE; dark 9DB4C6 → 7D90A0), darkest round the ends and nearly white along the straight top and bottom.
  - A white catch-light inside.
  - The groove has no inner rim, only a faint steel line at the ends.
- **Ring (`TimerGraphic.swift`):**
  - A pastel arc gradient, thinner (0.5 × lw).
  - Softer tip bead and disc outline.
  - Calmer in dark.
- **Secondary text (`Theme.swift` `muted`):** light 6E7B8C → 838C97, dark 97A3B2 → 8E99A7.
- Renders in `design/porcelain/` updated. `swift test` passes. Not run in the VM, nothing committed. Waiting on the user's verdict.

## 2026-11-22 (late night) — Porcelain theme, rebuilt to the reference

Asked for a theme "exactly same style both in light and dark" as Ahtasham's soft-UI shots (https://x.com/Ahtasham_Design/status/2124454666335584460; images `pbs.twimg.com/media/HXuUNsEakAAs2Rt`, `HXuUOdeagAALQAa`, `HXuUPNNbsAAll2z`, `HXuUQFga8AA2n4x`, `?format=png&name=large`). v1 was judged "nothing like the original ref quality", so v2 was rebuilt from pixel samples and side-by-side renders.

- New theme id `porcelain` (`EkagraCore/Settings.swift`, Android `Settings.kt` enum, `scripts/tart/themes.sh`). `Theme.porcelain` flag plus `raisedTop/raisedBottom`; colours in `Theme.swift`'s `porcelain(&t)`.
- `apple/Sources/Ekagra/Porcelain.swift` holds every material, with measured light values and graphite dark equivalents in `PorcelainPalette`:
  - `porcelainRaised` (pill: gradient F9FAFC→E7ECF0, fine grey edge BABFC2, white band inside, faint shadow scaled by height)
  - `porcelainCard`, `porcelainInset`, `porcelainSocket`
  - `Orb` (glass bead: pale radial body, thin tinted rim fading to white, white outer ring, faint grey shadow; `lit` = frosted mint with a blurred green core)
  - `PorcelainButtonFace` (steel rim 6C8B9F darkest at the ends, face EBF0F3→B6C4CE, in a groove)
  - `PorcelainKnob`, `PorcelainRail`
- Wired into the components: `ThemeCard` → `porcelainCard`; the switch is a raised pill with a bead taller than it; `DotStepper` uses a rail and an upright lilac knob; icon buttons are bezelled beads; the primary button is the steel Send face; `TimerGraphic` ring and bar (bar is the reference's progress bar with a soft glow).
- New test target `EkagraSnapshots` (`apple/Tests/EkagraSnapshots/ThemeBoardTests.swift`): renders off screen with `ImageRenderer`, never launches the app. It skips unless `EKAGRA_SNAPSHOT_DIR` is set. `ThemeBoardTests` covers any theme (`EKAGRA_SNAPSHOT_THEMES`); `PorcelainReferenceTests` rebuilds the reference's own pieces for comparison.
- Renders saved in `design/porcelain/` (app light and dark, and the reference rebuild in light and dark). `docs/product.md` Look table now lists seven themes, with a note on `design/themes.html`. The `apple/README.md` URL list includes `porcelain`, and the README documents the snapshot command.
- Status: `swift build` is clean and `swift test` passes all 33 core tests. Not run in the VM: the VM check was skipped by the user and the VM is stopped. Nothing is committed.
- The user approved v2 ("Looks right").
- Next / open:
  - Possibly a Porcelain card in `design/themes.html`.
  - The dark orbs could be a touch brighter if it looks muddy on a real display.
  - Check the window padding in the real app, so the card shadow (radius 30, y 16) isn't clipped.

## 2026-11-22 (night, later) — Interface check against the HIG

Read these HIG pages (through the DocC JSON at `developer.apple.com/tutorials/data/design/human-interface-guidelines/<page>.json`, which works where page scraping doesn't):
- Settings, Menus, Buttons, Windows, Panels, Popovers, Alerts
- Notifications, Toggles, Segmented controls, Typography, Charts, Writing

Compared them with the VM screenshots of every surface. The full table is in `docs/release.md` → "Interface check against the HIG".

### Fixes
- Settings windows (Apple Glass and themed) have no minimize button. Apple Glass Settings reopens on the last pane (`ekagra.settings.lastPane`).
- Right-click menu:
  - title-style labels without articles: "Skip to Break", "Restart Interval", "Add 5 Minutes"
  - no ⌘P (Print); the global shortcuts show instead
  - the Today and sync lines are grouped first, without icons
  - `MenuLine.hint` is new, for notes like "2 left"
- Buttons are title case everywhere: break screen, heads-up, notification actions, `primaryTitle`. This matches the Settings window.
- Export and Import results appear under the Backup row (`SyncController.backupNote`) instead of informational alerts. Errors and the Import choice are still alerts.
- Docs: `product.md` (menu section, button names) and `release.md` (the HIG table).

### Status
- `swift build` is clean; 33 tests pass.
- Redeployed to the VM, which is still at the lock screen. The user chose to skip the on-screen check for this pass and the guidelines pass before it. Both sets of changes are unchecked by eye; check them on the next VM session.
- Not committed.
- The demo video and assets still show the old labels ("Start break", ⌘P). Re-render after the user's look.

## 2026-11-22 (night) — Apple guidelines check

Checked the Mac app against:
- HIG: The menu bar → Menu bar extras, and Accessibility
- App Review 2.4.5
- the Energy Efficiency Guide (Timers)

The full table is in `docs/release.md` → "Apple guidelines check".

### Fixes
- `AppDelegate.applicationShouldHandleReopen` shows Settings. Opening Ekagra again reaches it even when macOS hides the menu-bar item (notch or crowding).
- `AppModel.retime()`:
  - 4 Hz with 20% tolerance only while an interval or the auto-start countdown is counting down
  - every 30 s when paused or idle
  - before this, a 4 Hz timer with no tolerance ran all the time
- `LookStore.effectiveTheme`: with Increase Contrast on, the custom themes draw as High Contrast. Apple Glass is left to the system. The saved theme and the timer style are unchanged.
- `DotStepper` is focusable, and the arrow keys move it (Full Keyboard Access).

### Deliberate deviations, recorded in release.md
- A click opens the panel, not a menu (the HIG prefers a menu). Right-click opens the full menu.
- English only, with no string catalog.
- Carbon `RegisterEventHotKey` for global shortcuts (not deprecated, and needs no Accessibility permission).

### Status
- `swift build` is clean; 33 tests pass.
- Deployed to the VM, but the VM was at its lock screen, so nothing was checked by eye. The agent doesn't type the VM password; the user must unlock it.
- Pending in the VM:
  - the menu-bar countdown after an idle start
  - Settings on reopen
  - dot-slider arrow keys
  - Increase Contrast
- Not committed (waiting for the user's first-commit go-ahead).

## 2026-11-22 (late) — Own repo, multi-edition layout, folder sync

### Repo
- Ekagra moved from the incubator (`my-vibe-apps-mono/apps/ekagra`) to its own private repo, **github.com/kanthi/ekagra**, cloned at `~/Workspace/Repos/ekagra`. The incubator keeps only a pointer README. Don't write there any more.
- **Nothing is committed yet.** The user said: "do not commit anything yet, I'll let you know once I have something to commit for first commit".

### Layout: one repo for every edition
- `apple/`: the Swift package (`Package.swift`, `Sources`, `Tests`, `Resources`) and its `scripts/` (bundle, notarize, tart). Scripts resolve paths from their own folder, so run them from `apple/`. VM tools and shots are now in `apple/build/vm-tools/`. The venv's absolute paths were rewritten for the move.
- `android/`: Gradle skeleton (Gradle 9.9.2, AGP 9.5.1, Kotlin 2.4.21, the same versions as Khoop).
  - `core` is pure Kotlin: the sync format and shared settings.
  - `app` is a Compose placeholder.
  - `./gradlew :core:test :app:assembleDebug` passed once, using Android Studio's JBR as `JAVA_HOME`.
  - **The user said to focus on macOS only for now and keep the Android folder only as structure.** Don't build out Android until asked.
- `shared/sync-format.md` (the file spec) and `shared/fixtures/archive-v1-phone.json`, which both `apple/Tests/EkagraCoreTests/SharedFixtureTests.swift` and `android/core/.../SharedFixtureTest.kt` read.
- `docs/`, `design/`, `icon/` and `demo/` stay at the root. The root README covers the product and its editions; `apple/README.md` has the build, VM and test-hook details.

### Sync and backup (macOS)
- Settings → Sync offers Off and Folder.
  - Folder is a folder the user picks, kept as a security-scoped bookmark.
  - Each device writes `Ekagra Sync/<Name>-<id8>.ekagra.json` and reads the others' files.
  - History merges with dedupe by key. The newest settings win.
- iCloud shows only when the build has the iCloud entitlement. The user wants it for the App Store release later.
- Export… and Import… use the same file. Import offers "History and Settings" or "History Only".
- Code: `EkagraCore/Archive.swift`, `Ekagra/Sync.swift`, plus hooks in `AppModel`, `AppDelegate`, `Windows` and `StatusItemController`. Both entitlement files gained user-selected read-write and app-scoped bookmarks.
- `adopting(_:)` now also keeps the device-only settings: shortcuts, menu-bar display, break alert and sound name. A phone's file leaves out those fields, so without this a Mac would reset them to defaults.
- User decision: **phones get no full-screen break.** Recorded in `docs/product.md` → Phones.

### Status
- `swift test`: 33 tests pass.
- `bundle.sh` builds a universal app.
- Redeployed to the VM after the move.
- Verified in the VM:
  - Folder sync with a fake second device: its settings and records merged, and dedupe worked.
  - The bookmark survived a rebuild.
  - Export saved 2 records. Import of the same file reported 0 new.
  - The native Sync tab shows Off/Folder, the folder, "Synced … with 1 other…", Export… and Import….
- Not checked by eye: the themed (custom) Settings Sync rows, because VNC scrolling didn't reach them.
- Next:
  - The user's first commit, when they say so.
  - macOS 14/15 VM testing.
  - Developer ID and notarization.

## 2026-11-22 — Removed the Ghatika, Usha and Instrument themes

The user asked to remove these three themes completely. Six remain: Aurora Glass (default), Apple Glass, Ink, Midnight, Forest and High Contrast.

### What changed
- `EkagraCore/Settings.swift`: the three `ThemeID` cases are gone. A saved theme of `ghatika`, `usha` or `instrument` decodes to Aurora Glass through the existing lenient decoding; a new test covers this.
- `Theme.swift`: the three builders are gone, along with code only they used: the `lume` glow and the `.serif` numerals (New York). Baskerville and New York are no longer used.
- Kept on purpose: the Water, Sunrise and Dial **timer styles**. They are a separate setting from the theme, so anyone can still pick them under Timer style.
- `Components.swift`, `TimerGraphic.swift`, `AppDelegate.swift`: comments and the lume shadow.
- `scripts/tart/themes.sh`: now covers six themes by default.
- Docs: `design/themes.html` (theme entries, unused web fonts, the "first set" note), `docs/product.md` (Look table, fonts), `README.md` (theme links).
- `demo/`: the rail shows six themes and the copy says "Six themes". The break and heads-up shots use Forest, and the Settings shot was retaken with six swatches. Three panel assets were deleted, and `prepare-assets.py` no longer takes an Instrument folder. The video is re-rendered.

### Status
- `swift build` is clean and 26 tests pass.
- VM: custom Settings shows the six swatches in two rows. The native Look picker builds its list from the same theme enum.
- The user changed some VM settings. The app's own defaults in the VM were reset with `defaults delete com.king.ekagra` before the new shots.
- Not committed yet. The VM is running, with Screen Sharing open.

## 2026-11-21 (night, last) — Demo video, Apple platform and security pass

### Demo video (`demo/`)
- `ekagra-demo.mp4`: 24 s at 1080p, built like Khoop's promo. The sequence:
  1. Logo.
  2. A Mac display with the panel, zooming into it, and the right-click menu.
  3. The heads-up card, then the full-screen break.
  4. A rail of the nine themes.
  5. Settings, Look and Shortcuts.
  6. Logo outro.
- `scene.html` holds the `render(t)` timeline, `render.mjs` drives headless Chrome into ffmpeg, and `prepare-assets.py` crops VM shots into `assets/` (about 2 MB). See the README there.

### Apple guidelines pass (see `docs/release.md`)
- Universal binary (arm64 + x86_64), with min OS 14.0 in both the Info.plist and Package.swift.
- **SDK stamp:** SwiftPM wrote the SDK version as 14.0, which put the app in compatibility mode on macOS 26+ (no Liquid Glass Settings or menus). `bundle.sh` now stamps the real SDK with `vtool -set-build-version`. Verified in the VM: the Settings tab bar, form and menu are now in the current style.
  - With the new SDK, the system menu no longer shows its SF Symbols. The code is unchanged, so this is the OS deciding. Left as is.
- App Sandbox and Hardened Runtime:
  - `Resources/Ekagra.entitlements` (sandbox only, ad-hoc) and `Ekagra-Distribution.entitlements` (adds CloudKit, network client and aps-environment, for a Developer ID or App Store team).
  - `bundle.sh` checks the result with `codesign --verify --strict`.
- Privacy manifest `Resources/PrivacyInfo.xcprivacy`: no tracking, no data collected, UserDefaults CA92.1.
- Info.plist keys added: InfoDictionaryVersion, DevelopmentRegion, SupportedPlatforms, LSApplicationCategoryType (productivity), NSPrincipalClass, ITSAppUsesNonExemptEncryption=false, automatic graphics switching, and the copyright line.
- **Test hooks:** `ekagra://` commands and `EKAGRA_*` env only work with `EKAGRA_TEST_HOOKS=1` (`TestHooks` in the new `System.swift`). `deploy.sh` and `suite.sh` pass it.
  - `EKAGRA_SUPPORT_DIR` is now a folder name inside the container's Application Support.
  - `deploy.sh` also wipes that test folder inside the container.
- **Open at login:** `LoginItem` uses `SMAppService.mainApp`, off by default. It's in custom Settings → Menu bar and native General → Menu bar, with a button to open Login Items when approval is needed.
- `scripts/notarize.sh`: notarytool submit, staple, spctl, zip. `bundle.sh` takes `SIGN_IDENTITY`, `PROFILE`, `VERSION` and `BUILD`.
- Already fine, so unchanged:
  - Notifications ask for permission in context.
  - Hot keys need no Accessibility permission.
  - Reduce Transparency is handled in `ThemeCard`.
  - macOS 26 APIs sit behind `#available`.

### Status
- `swift build` is clean, 25 tests pass, and `bundle.sh` builds universal and passes strict verify.
- VM (macOS 27), run `compliance-211943`:
  - It runs sandboxed: the data folder is in `~/Library/Containers/com.king.ekagra`, and no sandbox denials were logged.
  - On a normal launch it ignores `ekagra://quit`.
  - Apple Glass Settings, menu and panel all render.
- `keys-211130`: global shortcuts work (`meta` = Option over VNC).
- Not verified:
  - macOS 14 and 15: needs a tart image download.
  - The Intel slice: no Rosetta in the VM; installing it needs a download and accepting the license.
  - The Open at login toggle by hand.
  - Developer ID, notarization and CloudKit production: need a paid team.
- Nothing committed. The VM `ekagra-test` is still running.

## 2026-11-21 (night, latest) — Nine themes built, Settings to switch them, global shortcuts

### What was done
- All nine themes from `design/themes.html` are built: Aurora Glass, Apple Glass, Ghatika, Usha, Ink, Midnight, Forest, Instrument and High Contrast. Each works in light and dark, except Midnight, which is always dark.
- Code:
  - `EkagraCore/Settings.swift`: `ThemeID`, `AppearanceChoice`, `TimerStyle`, `ShortcutAction`, `KeyCombo`. Settings decode leniently, so old saved settings still load.
  - `Theme.swift`: `Theme` tokens, `LookStore`, `ThemeRoot`.
  - `Components.swift`: shared controls; replaces the deleted `Aurora.swift`.
  - `TimerGraphic.swift`: nine timer styles drawn with `Canvas`, plus the week chart.
- Apple Glass uses the real system pieces: `glassEffect` and `.glassProminent` buttons on macOS 26 and later, a real `NSMenu` with SF Symbols, a tabbed `NSTabViewController` Settings window (General, Look, Shortcuts, iCloud), and a Swift Charts History. On 14–15 it falls back to materials.
- Settings → Look: a theme swatch grid, Appearance (Follow system, Light, Dark) and Timer style (theme default or any of the nine).
- Fonts are all built into macOS: Baskerville (Ghatika), New York (Usha), Charter (Forest) and SF Mono (Ink, Instrument).
- Global shortcuts (`HotKeys.swift`):
  - They use Carbon `RegisterEventHotKey`, so no Accessibility permission is needed.
  - Defaults: ⌃⌥Space start/pause, ⌃⌥E panel, ⌃⌥S skip. "+5 min" has none.
  - A recorder in both Settings windows: Esc cancels, Delete clears, and hot keys are suspended while it records.
  - A combo another app already owns is flagged.
- Instrument dial: the clock is smaller (0.5×) so it no longer overlaps the tick marks.
- Test links added: `ekagra://theme/<id>`, `appearance/<x>`, `timer/<style|default>`. New script `scripts/tart/themes.sh`.
- Docs: product.md has the Look and Keyboard shortcuts sections, and the README covers themes and the keys test.

### Status
- `swift build` is clean. 25 tests pass.
- VM runs:
  - `themes-20261121-205538`: all nine themes in both modes across every surface look right. The app stayed alive at about 8.5% CPU and 142 MB.
  - `keys-211130`, with Finder in front: ⌃⌥Space started the timer, ⌃⌥E opened the panel, ⌃⌥Space paused it. Both Settings windows show the shortcuts.
- VNC gotcha: `alt` arrives as Command, so it opened the emoji picker. Use `meta` for Option.
- Not verified:
  - recording a new shortcut by hand
  - Reduce Transparency and Increase Contrast
  - multiple displays
  - macOS 14–15 fallbacks (the VM runs macOS 27)
- Nothing committed.

### Next
- Demo video (like Khoop's) in `demo/`, then an audit against Apple's macOS guidelines (versions, security, permissions).

## 2026-11-21 (late night) — Theme mockups

The user asked for more themes and an "Apple Glass" theme built purely from Apple's official macOS UI resources.

### What was done
- New `design/themes.html`: one page with Light/Dark and Focus/Break switches, a live clock, a gallery of all themes, and a detail view of the chosen theme. The detail view shows the panel, the right-click menu and the heads-up card on a fake desktop, then the full-screen break, Settings and History.
- Published as a private artifact: https://claude.ai/artifact/NtyAskbZXEPbDyuX15Ae15
- Nine themes. Each is a set of colour variables plus a timer style:

| Theme | Timer style |
|---|---|
| Aurora Glass | dots (current look) |
| Apple Glass | ring |
| Ghatika | water bowl with 24 rim marks |
| Usha | rising sun |
| Ink | bar |
| Midnight | dim dots (always dark) |
| Forest | leaves |
| Instrument | lume dial |
| High Contrast | blocks |

- Apple Glass uses only system pieces:
  - Material: Liquid Glass (`NSGlassEffectView` / SwiftUI `glassEffect`) on macOS 26; the `NSVisualEffectView` popover material on macOS 14–15.
  - Colour: system accent for controls, system orange for focus and mint for breaks.
  - Type and icons: SF Pro and SF Symbols.
  - Menus and windows: a real `NSMenu`, a toolbar-tab Settings window with a grouped form, and a Swift Charts history.
- Suggested first set: Aurora Glass (default), Apple Glass, Ghatika, Ink.
- Settings mockup adds a "Look" group with theme, appearance (follow system / light / dark), timer style and sounds.
- Checked in the built-in browser via the local `ekagra-design` server: light and dark, with no console errors.

### Next
- The user picks the themes. Then build a `Theme` model in Swift: move the palette, materials and timer style out of `Aurora.swift`, and add the Look settings and the timer renderers. Verify in the tart VM.
- Nothing committed.

## 2026-11-21 (night) — Renamed Focus → Ekagra, moved to apps/ekagra

The user chose the name **Ekagra** (Sanskrit: one-pointed focus) instead of Kairos. The old name clashed with macOS Focus modes. The plan is for the app to get its own repository after product and design freeze.

### What changed
- Folder: `git mv apps/focus apps/ekagra`. The old folder is gone. Deleted the stale `.build/` and `build/` outputs.
- Targets:
  - `Sources/Focus` → `Sources/Ekagra`
  - `Sources/FocusCore` → `Sources/EkagraCore`
  - `Tests/FocusCoreTests` → `Tests/EkagraCoreTests`
  - `Package.swift` updated; product and executable are named `Ekagra`.
- App-name strings:
  - The `FocusSettings` type is now `EkagraSettings`.
  - Bundle ID `com.king.ekagra`; URL scheme `ekagra://`; iCloud container `iCloud.com.king.ekagra`.
  - Test env vars `EKAGRA_*`; Application Support folder `Ekagra`; UserDefaults key `ekagra.settings.v1`.
  - "Ekagra Settings", "Quit Ekagra", the menu-bar accessibility label, "no Ekagra account".
- Words that mean the focus interval itself stay as they are: "Focus · 1 of 4", "Focus done", `FocusEntry`, `FocusRecord` and `CompletedFocus`.
- Scripts:
  - `bundle.sh` builds `build/Ekagra.app`.
  - The tart scripts use the VM `ekagra-test` (renamed with `tart rename focus-test ekagra-test`), `~/EkagraTest` inside the VM, and `EKAGRA_VM` / `EKAGRA_IPSW`.
- Other files:
  - Icon SVG `aria-label`s and the title and menu text in the Aurora mockup.
  - `make_icons.py` paths.
  - Root `.claude/launch.json` config is now `ekagra-design`.
  - Root README catalog row.
  - App README and `docs/product.md` now include the name, its meaning, the pronunciation and the future-repo note.
- Older entries below still say Focus / `apps/focus`; they are history.

### Status
- `swift test` passes 16/16. `build/Ekagra.app` is built and ad-hoc signed; `codesign -v` is OK. Not launched on the host.
- Nothing committed. Git will show the move as a rename once the files are staged.
- The VM may still have a leftover `~/FocusTest` folder from earlier runs. It is harmless; remove it next time the VM is up.
- The `design/mockups.html` Soft Frost / Instrument mockups and old icon studies are kept as design history.

## 2026-11-21 (19:51) — Release build

- `swift test` passes 16/16.
- `scripts/bundle.sh` produced `build/Focus.app` (arm64 release, ad-hoc signed, 2.8 MB); `codesign -v` passes.
- The app was not launched on the host. To run it, use the tart VM: `scripts/tart/up.sh --window` then `scripts/tart/deploy.sh`.
- Nothing committed.

## 2026-11-21 (evening) — Aurora Glass built, following the system appearance

The user chose "Glass, follow system": Glass light in Light Mode, Glass dark in Dark Mode. This replaces the earlier Navy, dark-only build.

### What was done
- `Aurora.swift`:
  - New `AuroraRoot` reads the system colour scheme into `\.glassDark`, then renders its content in the dark scheme (light-on-glass).
  - Every hosted root uses it: `FloatingPanel`, the heads-up card, the break overlay and the windows.
  - `auroraCard` draws: behind-window blur (`.fullScreenUI` with the aqua appearance for light, `.hudWindow` with darkAqua for dark), a navy tint (34% light / 46% dark), a white sheen, the glow and the rim. It has a new `shadow:` parameter.
  - `FrostTile`, `Pill`, the glass buttons and `Well` take lighter or darker values from `glassDark`.
  - New `.glassText()` adds a soft shadow under large type in Glass light.
- `main.swift` no longer forces the dark appearance.
- `Palette`: `muted` and `dim` are now white-based, so they work on both glasses.
- Settings and History windows are transparent (`isOpaque = false`, clear background). Each whole window is one glass card (radius 24, no inner shadow).
- The full-screen break uses the real blurred desktop plus a navy tint (18% light / 34% dark) instead of `AuroraBackdrop`. `AuroraBackdrop` is now unused but kept.
- `docs/product.md` Look section and the README platform line are rewritten for Aurora Glass.

### Status
- `swift build` passes and `swift test` passes 16/16.
- The VM suite ran in Light and Dark Mode. Checked: panel, menu, Settings, History, heads-up, and break waiting / running / over.
- Verified the earlier fixes:
  - the panel shadow has no hard edge (pixel check);
  - the break tiles are normal height.
- Raised the light tint from 26% to 34% after a close look; the panel was rechecked in the VM.
- The VM is stopped. Nothing committed.

### Still not verified
- Mouse and keyboard on the custom drop-down (arrows, Return, Esc, ⌘Q).
- Switching appearance while a window is open: the mode should flip live.
- Reduce Transparency.
- Multiple displays.

## 2026-11-21 (night, later) — Glass version of the Aurora mockup

The user asked for another version of the design with a glass background.

### What was done
- `design/mockups-aurora.html` now has a Navy / Glass switch at the top. The page opens on Glass.
- Glass uses clear frosted cards over a desktop wallpaper: a light white tint, 36 px blur, a bright rim and a soft text shadow. The tiles are lighter. The full-screen break blurs the desktop instead of drawing the aurora backdrop.
- A compare box lists the trade-offs: Glass picks up the wallpaper's colours, but legibility depends on the wallpaper.
- Republished to the same Artifact: https://claude.ai/artifact/FfZM1Fj3atKkdicAXBE7yo
- Checked the panel section at 1280 px in the browser pane.

- Added a third option, **Glass dark**: the same frosted glass with a dark tint (about 46% navy), shown over a night wallpaper. The switch now offers Navy / Glass light / Glass dark. Fixed the primary button losing its white fill in Glass dark. Republished; checked the panel and break sections in Glass dark at 1280 px.
- A possible plan noted on the page: follow the system appearance, using Glass light in Light Mode and Glass dark in Dark Mode.

### Decision pending
Navy (already built in the app), Glass light, Glass dark, or Glass following the system appearance. If Glass: in `Aurora.swift`, `auroraCard` gets a lighter tint over the behind-window blur, `FrostTile` gets lighter blobs, and the break screen drops `AuroraBackdrop` for the plain blurred desktop.

## 2026-11-21 (late night, last) — Aurora restyle built (dark only), paused mid-check

The user chose Aurora, dark only. Defaults I picked: a custom glass drop-down (the user wanted the drop-down in this look too), coral for focus, cyan for breaks.

### What was done
- `Sources/Focus/Aurora.swift` replaces `Glass.swift`. It holds:
  - `auroraCard` (navy glass with an inner glow, behind-window blur; solid navy when Reduce Transparency is on)
  - `DotField` and `DotCount`
  - `FrostTile` and `TileText`
  - `Num` (dimmed seconds and units)
  - `Pill`
  - `AuroraButtonStyle`
  - `AuroraSwitch`, `ChipPicker`, `DotStepper`
  - `AuroraBackdrop`, `Well` and `WellRow`
- `Palette` now holds the Aurora colours. The break accent is cyan.
- `main.swift` forces the dark appearance for the whole app.
- Restyled surfaces:
  - Panel: pill, label, 64 pt clock, dot field, Today/Next tiles, white primary button.
  - Right-click: a custom glass `MenuView` in a `FloatingPanel` replaces the `NSMenu`. Arrows, Return, Esc and the ⌘P/Y/,/Q shortcuts work.
  - Heads-up card.
  - Full-screen break: aurora backdrop, card with state-specific tiles. Other displays show the time only.
  - Settings: dot steppers, chip pickers, glass switches in wells.
  - History: dot-matrix week chart, trend pill against last week. `AppModel` now loads 14 days.
- Fixes after the first VM screenshots:
  - The shadow was clipped by the window edge. Panels now have 36 pt padding, a tighter shadow and adjusted anchor offsets.
  - Break-screen tiles stretched tall; they now have a maximum height.

### Status
- `swift build` passes and `swift test` passes 16/16.
- The first VM suite run showed every surface in the new look.
- The second suite run, after the shadow and tile fixes, was interrupted by the user. Those two fixes are built but **not verified in the VM**.
- The custom drop-down's keyboard handling was not tested by hand.
- The VM is stopped. The `focus-design` preview server is stopped. Nothing committed.

### Next steps
1. `scripts/tart/up.sh`, then `scripts/tart/suite.sh`. Check the panel edge (no hard shadow step) and the break tiles (normal height).
2. Mouse and keyboard test of the glass drop-down: arrows, Return, Esc, ⌘Q, and the click-outside close.
3. Update `docs/product.md` (Look section) and the README platform line for Aurora.

## 2026-11-21 (late night, later) — "Aurora" restyle mockup (decision pending)

The user shared a new reference: a dark navy glass card lit from inside, a dot field, frosted tiles with blue, rose and lilac light, and numbers with dimmed cents. They want every window, the drop-down included, in this style, and asked for a mockup before any code changes.

### What was done
- `design/mockups-aurora.html` mocks every surface in this look:
  - panel (focus/break switch and a live 30× clock)
  - custom glass drop-down
  - heads-up card with 10 countdown dots
  - full-screen break
  - Settings: dot-step sliders, glass switches
  - History: a dot-matrix week chart
- The dot field is the timer: lit columns are the time left. Seconds and units are dimmed like the reference's cents. Focus glows coral and breaks glow cyan.
- Published as a private Artifact: https://claude.ai/artifact/FfZM1Fj3atKkdicAXBE7yo
- Added `/.claude/launch.json` at the repo root, with a `focus-design` static server for the design pages (python http.server on 127.0.0.1:8765). The browser pane needs it to render blur effects.
- Checked at 1280 px in the browser pane: the panel section renders correctly. The other sections were not reviewed one by one.

### Decisions waiting on the user
1. Dark only (recommended), or a light version too?
2. Custom glass drop-down, or keep the native menu? Custom means rebuilding keyboard navigation and VoiceOver.
3. Keep coral for focus and cyan for breaks, or use the reference's blue-and-red throughout?

### Build notes if chosen
- Replaces the system Liquid Glass styling with custom drawing.
- Settings and History become custom SwiftUI cards instead of native forms.
- With Reduce Transparency on, fall back to solid navy.

## 2026-11-21 (late night) — Hands-on test in the VM with the mouse

The user asked for the app to be tested. Everything was driven by real VNC mouse clicks and keys in the `focus-test` VM, at 2 s per minute. Nothing ran on the host.

### Passed
- **Panel:**
  - opens from a left click on the status item
  - typing a label works
  - Start, Pause and Resume work; the paused glyph shows
  - clicking outside closes it
  - the gear opens Settings
- **Right-click menu:**
  - shows the status line and the label
  - +5 min adds the delay, and the menu then shows "(1 left)"
  - Settings… opens Settings
  - Quit Focus quits
- **Full-screen break:**
  - appears with the label in the text
  - Esc hides it, the menu bar shows "Break", and the panel offers Start break
  - Start break from the panel brings back the running screen
  - End break early leads to "Break's over", with round 2 next
  - Start focus starts round 2
- **Notification mode:**
  - selected in Settings with the mouse
  - no full screen appears
  - the permission prompt shows the app icon (allowed inside the VM)
  - "Focus done" notification with the label
  - the "Break's over" notification's Start focus action starts focus
- **Auto-start, both options on:**
  - the break starts by itself
  - "Focus starts in 3 seconds" with Cancel
  - focus resumes and the screen clears
- **Persistence:** after Quit and relaunch, the history (Today 2 focus) and the Notification setting are kept. The running timer resets, as the spec says.

### Fixed during the test
- Stale notifications: "Focus done" stayed in Notification Center after the break, and its Skip / +5 min actions would have acted on the next focus.
  - `Notifier` now removes delivered notifications once their moment has passed.
  - It also ignores actions from stale notifications.
  - Verified: Notification Center was empty after relaunch.
- Settings copy: the auto-start subtitles said "Off: …" even while the toggle was on. They now say "When off, …".

### Still not verified
- iCloud sync (needs a signed build)
- multiple displays
- real sleep/wake
- the Space-bar shortcut in the panel
- the heads-up card's +5 min / Skip buttons clicked with the mouse (they only showed during timed runs)

### VM window
- `scripts/tart/up.sh --window` boots the VM in a window on the host for hands-on use. Focus still runs only inside the VM. The VM was left running that way with Focus at real speed and its settings reset to defaults. Stop it with `scripts/tart/down.sh`.

### Small observations, not fixed
- The menu-bar time and the panel time can differ by one second for a moment, because they refresh on different ticks.
- An open panel covers notification banners, since it sits at status-bar level.
- vncdotool types capitals in lower case. This is a test-tool quirk, not an app bug.

## 2026-11-21 (night) — First app build, tested in a tart VM

**Rule from the user: never launch Focus on the host Mac.** Build on the host; run and test only inside a tart macOS VM (`scripts/tart/`). This is also saved in Claude's memory.

### What was done
- SwiftPM package (swift-tools 6.0, Swift 5 language mode, macOS 14+):
  - `FocusCore` holds the engine:
    - phases, rounds and long breaks
    - heads-up at 10 s
    - +5 min at most twice in a row, reset when a break is taken or skipped
    - skipping, ending a break early, sleep-safe end dates
  - `Focus` is the app.
  - 16 XCTest tests pass.
- App surfaces, following the mockups:
  - Menu-bar glyph and time.
  - Left click opens the glass panel (dial, label, Start/Pause, Skip, Today line).
  - Right click opens the native menu.
  - The heads-up card closes itself after 3 s.
  - The full-screen break runs on every display, with Waiting / Running / Over states and Esc to hide.
  - Auto-start for breaks and for focus (the focus start has a 5 s cancellable countdown).
  - A Notification alert mode with action buttons.
  - Settings and History are native grouped forms.
  - SwiftData history uses CloudKit only when the build has the iCloud entitlement.
- `Resources/AppIcon.icns` comes from the chosen glass icon (`design/tools/make_appicon.sh`).
- `scripts/bundle.sh` builds and ad-hoc signs `build/Focus.app`. Info.plist has LSUIElement and the `focus://` URL scheme.
- `scripts/tart/{env,up,deploy,suite,down}.sh` are adapted from meter-gpui:
  - The VM `focus-test` is cloned from `meter-test`.
  - deploy refuses to run unless `kern.hv_vmm_present` is 1.
- Fixes found in the VM:
  - The panel and heads-up card had zero size, because of NSHostingView `preferredContentSize`.
  - The first heads-up was laid out wrong.
  - History rows were cut off, so the window is now 640 pt tall.
  - +5 min now scales with the test clock.
  - Closing windows is now `focus://close-windows`; a System Events keystroke had triggered a privacy prompt.

### Status
- `swift build` and `swift test` pass (16/16).
- The suite ran in the VM (guest macOS 27.0.1) in light and dark. Correct:
  - panel idle and running, menu, Settings, History
  - heads-up, delay to "(1 left)"
  - break waiting, running and over, and hide
- Idle cost in the VM: about 5% CPU and 130 MB RSS. Not tuned.
- Not verified:
  - real iCloud sync (needs a signed build with a team)
  - the Notification alert mode
  - multiple displays
  - sleep/wake on a real machine
  - clicking controls with the mouse (the suite drives the app through URL commands)
- The heads-up card's glass buttons look dimmed while Focus isn't the active app.
- Nothing committed.

### Next steps
- Mouse-driven checks in the VM over VNC: click the status item, the buttons, and Esc.
- Check the Notification alert mode in the VM. It needs the notification permission prompt answered.
- Signing and iCloud container, once the user has a team.
- Consider a lower idle tick rate: 0.25 s while running, none when idle.

## 2026-11-21 (evening) — Full-screen breaks, auto-start, 10-second heads-up

### Requests (from the user)
- Break alerts should be **full screen**.
- There should be an **auto-start option**, with choices to skip and so on.
- A **countdown card 10 seconds before the break** that closes itself after 2–3 seconds.

### Done
- `docs/product.md`: new **Breaks** section covering:
  - the heads-up card: 10 s before, closes after about 3 s, with +5 min and Skip break
  - the full-screen break: default, every display, Esc hides it
  - the waiting, running and over states and their buttons
  - "Start breaks automatically" and "Start focus automatically" (5-second cancellable countdown), both off by default
  - a Break alert choice: Full screen or Notification
  - how skips and delays are counted
  - build notes: a borderless window per screen at a high level on all Spaces; the heads-up card is Focus's own floating window because system notifications can't be closed on a timer
  
  The non-goal now says the full screen is always dismissible. The sync list now includes the break and auto-start settings.
- `design/mockups.html`:
  - New section 03, Heads-up. A looping card in light and dark, with a count ring, +5 min and Skip, and a hairline that runs down over 3 s.
  - New section 04, Full-screen break. An interactive Mac screen with the light/dark look, both auto-start switches, "Play from 10 s before" (card, then the takeover), and buttons to jump to the Waiting, Running and Over states. The takeover covers the screen with blurred glass and a mint break dial; the menu bar stays on top.
  - Section 05 is the old banner screen, renamed as the Notification alternative.
  - The Settings form has a new "Breaks" group: Break alert pop-up, Heads-up, Start breaks automatically, Start focus automatically, Sound.
  - The mint is darker (#1E9E78 / #4FD3A8) so white text on the mint buttons is readable.
- Republished the Artifact as v4 at the same URL.

### Status
- The script passes `node --check`. The console shows no errors.
- Checked at 1280 px: the heads-up section, and the full-screen Waiting state in light.
- Not looked at: the Running and Over states, the dark takeover, phone width (the screen has `min-height: 560px`, so it should fit), and the Play sequence end to end.
- No app code yet. Nothing is committed.

### Follow-up: delay limit (decided by the user)
- **+5 min is limited to twice in a row** for the same break, from either the heads-up card or the full screen. After the second delay the button is greyed out and reads "No more delays". The count resets when a break is taken or skipped.
- This is in `docs/product.md` (Breaks section) and in the mockup: the button reads "+5 min (2 left)", then "(1 left)", then is disabled.
- Tested in the browser by clicking through the buttons. Republished as Artifact v5.

### Open questions
- Should the full screen cover all displays, or only the active one? It's set to all for now.

## 2026-11-21 (later) — Direction chosen: Soft Frost on native glass

### Decision (from the user)
- Use **Soft Frost**, but with a **glass effect like the macOS defaults**. Instrument is dropped.

### Done
- `design/tools/make_icons.py`: added `frost_glass()`, which writes `design/icons/glass-{light,dark,tinted}.svg`. These are the candidate app icons: a clear glass dial with a coral arc over a soft lit backdrop of coral, lilac and sky blobs.
  - The earlier `frost-*` and `instrument-*` SVGs stay in the repo as explored alternatives. The page no longer uses them.
- `design/mockups.html` is rewritten for the single chosen direction. Each section now shows the same UI in the Light and Dark looks, over a colourful wallpaper so the glass reads.
  - It uses a `.glass` primitive: translucent fill, `backdrop-filter` blur and saturate, and a specular rim done with a masked gradient border.
  - Main buttons are glass-prominent, tinted with the accent, and keep the iridescent bloom as the Soft Frost signature. Secondary buttons are clear glass.
  - Settings and History are now native grouped forms (system slider with ticks, switches, pop-up buttons).
  - Added a new setting row: "Start the next interval automatically", off by default to match the spec.
- `docs/product.md`: added a **Look** section. It covers macOS 26 `glassEffect` and the `.glass` / `.glassProminent` button styles, the `.ultraThinMaterial` fallback on macOS 14–15, grouped forms, the accent rules and the icon.
- Republished the same Artifact (v3): https://claude.ai/artifact/HhPKhjUeT7bxEpnBQk8uCW. The old frost and instrument icon files were removed from the published copy.

### Status
- Checked in the built-in browser at 1280 px: panel, drop-down and interval-end sections, light and dark looks, no console errors.
  - Fixed: the not-yet-done round dots were invisible in the dark look.
  - Local `file://` previews can't load the relative icon images in the banner (it shows an empty square there). The published Artifact serves them.
- Not checked: phone width, and the settings, history and icon sections in the browser.
- Still no app code, and nothing is committed.

### Next steps
1. Approve the glass icon, then export the AppIcon set and replace `icon/AppIcon.*`. An Icon Composer `.icon` with separate glass layers is worth considering for macOS 26.
2. Scaffold the SwiftUI app. Same plan as below, plus `glassEffect` with availability checks.

## 2026-11-21 — Platform decision, spec update, design mockups

### Decisions (from the user)
- Focus is **macOS only for now**, with an **optional iCloud sync** of its data.
- The user's 20-image mood board covers the whole look: the app icon, the UI and the menu-bar icon. It mixes tactile dark hardware (slot sliders, knobs, lume), milky frosted pills with iridescent edges, liquid glass, and skeuo icons.
- The user also asked for the **menu-bar drop-down** to be mocked.

### Done
- `docs/product.md`: added Platform (macOS 14+, SwiftUI `MenuBarExtra` + Settings + History windows), iCloud sync (opt-in, off by default, CloudKit private DB via SwiftData; the running timer does not sync), and the right-click drop-down menu. Adjusted the non-goals so iCloud sync is allowed but a Focus account isn't.
- `README.md` (app) and the root catalog row now say "spec + mockups".
- `design/tools/make_icons.py` (stdlib only) generates:
  - `design/icons/`: `frost-{light,dark,tinted}.svg` and `instrument-{dark,light,tinted}.svg` (1024 px macOS squircle).
  - `design/menubar/`: template glyphs `focus`, `break`, `paused`, `idle`, `done`, and `arc-{100,75,50,25}`, on an 18 pt grid.
- `design/mockups.html` (self-contained; no doctype because the Artifact publisher wraps it) shows both directions side by side:
  1. the menu-bar item and panel (live countdown, pause and skip work, the label can be edited)
  2. the right-click drop-down
  3. the interval-end banner and the waiting state
  4. Settings (working sliders, alert toggles, iCloud sync switch)
  5. History (7 days, sample data)
  6. app icon comparison (current, Frost, Instrument; size ladder; Docks in light and dark)
  7. the menu-bar glyph table and display modes

  Controls on the page: Mac look (auto/light/dark), interval (focus/break), and a 30× demo clock.
- Published as a private Artifact: https://claude.ai/artifact/HhPKhjUeT7bxEpnBQk8uCW. It publishes `icon/AppIcon.png` as `current-icon.png`; opened locally, the page falls back to `../icon/AppIcon.png`.

### Status
- No app code yet. Nothing is committed.
- The mockups page was checked in the built-in browser at 1280 px in the light look, with no console errors. The other screen widths and the dark look were not reviewed screen by screen.
- No PNG exports of the new icons yet: there is no rasteriser on this Mac (rsvg/cairo/ImageMagick are missing), and `qlmanage` fills the background white. Export them once a direction is picked.

### Next steps
1. The user picks a direction (Soft Frost or Instrument), or a mix of the two.
2. Replace `icon/AppIcon.*` with the chosen icon and export the AppIcon set (16–1024 @1x/@2x).
3. Scaffold the SwiftUI app in `apps/focus/` (Xcode project or SwiftPM + app bundle script):
   - `MenuBarExtra(.window)` panel and an `NSMenu` for right-click
   - a timer engine that keeps working across sleep and wake
   - `UNUserNotificationCenter` alerts
   - SwiftData models with a CloudKit container behind the sync toggle
4. Add the stack-specific ignores (Xcode userdata, build/) to `.gitignore`.

### Open questions
- Does the user have a paid Apple Developer team for the iCloud container? CloudKit sync needs one.
- Should the menu-bar default be "glyph + time" or "glyph only"?
