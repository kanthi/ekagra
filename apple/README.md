# Ekagra for Apple platforms

The macOS app, and later the iPhone app. Everything here is run from this folder (`cd apple`).

Product spec: [../docs/product.md](../docs/product.md). Release and permissions: [../docs/release.md](../docs/release.md).

## Layout

| Path | What |
|---|---|
| `Sources/EkagraCore/` | Timer engine, settings, history maths. No UI; covered by tests. |
| `Sources/Ekagra/` | The app: menu-bar item, glass panel, drop-down menu, heads-up card, full-screen break, Settings, History, SwiftData store, notifications. |
| `Tests/EkagraCoreTests/` | Engine and sync-format tests (`swift test`). `SharedFixtureTests` reads `../shared/fixtures/`. |
| `Resources/AppIcon.icns` | App icon, made by `../design/tools/make_appicon.sh`. |
| `Resources/*.entitlements`, `Resources/PrivacyInfo.xcprivacy` | Sandbox entitlements (local and distribution) and the privacy manifest. |
| `scripts/bundle.sh` | Builds `build/Ekagra.app`: universal, sandboxed, Hardened Runtime, ad-hoc signed (or Developer ID with `SIGN_IDENTITY`). Builds only; never launches. |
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
- Off-screen theme renders, no app launch (safe on the host): `EKAGRA_SNAPSHOT_DIR=/some/folder EKAGRA_SNAPSHOT_THEMES="porcelain ink" swift test --filter EkagraSnapshots` writes `<theme>-light.png` / `<theme>-dark.png` of the panel, Settings rows and heads-up, plus `porcelain-ref-*.png` (the reference shots' pieces rebuilt). Without the variable the tests skip.
- `perf.sh [theme] [seconds]` measures the app's CPU, memory and energy in the VM for each state (idle, focus with each window open, break screen up and hidden), using `top`. Run `deploy.sh 60` just before.
- `themes.sh [theme …]` screenshots every theme (or the ones named) in light and dark: break screen, panel, menu, Settings, History and heads-up, into `build/vm-tools/shots/themes-<time>/`.

Keyboard shortcut check: `build/vm-tools/keys-test.sh` (local, ignored). Over VNC, vncdotool's `meta` arrives in macOS as Option and `alt` as Command, so ⌃⌥Space is sent as `ctrl-meta-space`.

### Test hooks

These are for the VM scripts, and work only when the app is launched with `EKAGRA_TEST_HOOKS=1` (the scripts do this). A normal launch ignores them.

- `EKAGRA_SECONDS_PER_MINUTE=1`: a "minute" lasts 1 second, so a 25-minute focus takes 25 s.
- `EKAGRA_SUPPORT_DIR=name`: history folder name inside the app's Application Support (the sandbox keeps it in the container).
- `EKAGRA_AUTOSTART=1`: starts a focus interval at launch.
- URL commands: `ekagra://panel`, `menu`, `settings`, `history`, `close-windows`, `start`, `pause`, `start-break`, `start-focus`, `skip`, `delay`, `end-break`, `hide-break`, `headsup` and `quit`. Theme switches: `ekagra://theme/<id>` (`aurora`, `appleGlass`, `ink`, `midnight`, `forest`, `porcelain`, `highContrast`), `ekagra://appearance/<system|light|dark>` and `ekagra://timer/<style|default>`.

## Sync

Settings → Sync offers **Off** and **Folder** (a folder you pick, for example in Google Drive, Dropbox, OneDrive or iCloud Drive), plus **Export…** and **Import…** of a backup file. The file format is in [../shared/sync-format.md](../shared/sync-format.md).

**iCloud** appears only in a build signed with a team that owns the container `iCloud.com.king.ekagra`, which is planned for the App Store release. The ad-hoc build doesn't show it.

## iPhone later

When the iPhone app starts, it gets its own target next to `Sources/Ekagra`, sharing `EkagraCore`. Phones have no full-screen break: a break is a notification (and a Live Activity on iPhone).
