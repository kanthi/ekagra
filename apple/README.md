# Ekagra for Apple platforms

The macOS app, and later the iPhone app. Everything here is run from this folder (`cd apple`).

Product spec: [../docs/product.md](../docs/product.md). Release and permissions: [../docs/release.md](../docs/release.md).

## Layout

| Path | What |
|---|---|
| `Sources/EkagraCore/` | Timer engine (including Overtime/Flowtime), settings (`TimerFont`), history maths (dot-matrix scaling, peak hour, streaks). No UI; covered by tests. |
| `Sources/Ekagra/` | The app: B1 Bold Pie Dial menu-bar glyph, Direction B1 glass panel & full-screen break with Swell Wave, right-click menu, heads-up card, 1A OLED Dot-Matrix Settings & History, SmartAwareness (call/idle), offline synthesized chimes, AppIntents Shortcuts, SwiftData store, notifications. |
| `Tests/EkagraCoreTests/` | Engine and sync-format tests (`swift test`). `SharedFixtureTests` reads `../shared/fixtures/`. |
| `Resources/Relay.icon` | Relay Original in Icon Composer with default, dark, clear and tinted appearances. `bundle.sh` compiles it with `actool`. See [App icon](#app-icon). |
| `Resources/Relay.icns` | Multi-resolution fallback for older toolchains. |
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

Relay Original is the bundled icon. Settings → Appearance → Dock icon changes the running app’s icon while Settings or History is open. The choice stays on this Mac. Selecting Relay Original clears the override so macOS can apply the system appearance. Finder always uses the bundle icon.

The bundle script compiles `Resources/Relay.icon` with `actool`. The default and dark appearances use the graphite artwork. A dedicated monochrome SVG supplies the clear and tinted appearances. Older toolchains use `Resources/Relay.icns`. Settings offers the eight Relay finishes. The original Glass Dial artwork remains in `Resources/AppIcon.icon`, and saved Glass Dial selections fall back to Relay Original.

To regenerate the resources from the approved artwork, run this from the repository root with Xcode 26 or newer.

```bash
bash design/tools/make_relay_icons.sh
```

The script exports the 1024 px artwork, the multi-resolution fallback, six previews in `apple/build/relay/` and nine 256 px images in `apple/Sources/Ekagra/DockIcons/`. SwiftPM and the signed app both include the Dock images.

## Sync

Settings → Sync offers **Off** and **Folder** (a folder you pick, for example in Google Drive, Dropbox, OneDrive or iCloud Drive), plus **Export…** and **Import…** of a backup file. The file format is in [../shared/sync-format.md](../shared/sync-format.md).

**iCloud** appears only in a build signed with a team that owns the container `iCloud.com.king.ekagra`, which is planned for the App Store release. The ad-hoc build doesn't show it.

## iPhone later

When the iPhone app starts, it gets its own target next to `Sources/Ekagra`, sharing `EkagraCore`. Phones have no full-screen break: a break is a notification (and a Live Activity on iPhone).
