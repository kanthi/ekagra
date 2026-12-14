# Platform, security and release

How Ekagra meets Apple's requirements for a Mac app: which systems it supports, what it is allowed to do, and how a build becomes something people can download.

## Supported systems

| | |
|---|---|
| macOS | 14 Sonoma, 15 Sequoia, 26 Tahoe, 27 (current). `LSMinimumSystemVersion` 14.0 and the SwiftPM platform `.macOS(.v14)` agree. |
| Macs | Universal binary: Apple silicon (arm64) and Intel (x86_64). |
| SDK | Built with the current SDK (27.2). `bundle.sh` stamps that SDK into the binary (SwiftPM writes the deployment target there instead), so macOS 26 and later give the app the current design: Liquid Glass controls, menus and toolbars. |
| New APIs | Anything newer than macOS 14 sits behind `#available` (for example `glassEffect` and `.glassProminent` on 26). The compiler enforces this, because the deployment target is 14. Older systems get materials and bordered controls instead. |

## What the app may do

Ekagra runs in the **App Sandbox** with the **Hardened Runtime**, and asks for as little as it can.

| Area | What Ekagra does | Permission prompt |
|---|---|---|
| Files | Its own container (`~/Library/Containers/com.king.ekagra`): settings in UserDefaults and history in a SwiftData store under Application Support. Beyond that, only what you pick in an Open or Save panel: the sync folder (remembered with a security-scoped bookmark) and backup files. | None (picking the folder is the consent) |
| Network | None in local builds. Developer ID and App Store builds add `network.client` for CloudKit only. | None |
| iCloud | Off by default. When on, it uses your private CloudKit database in `iCloud.com.king.ekagra`. There's no Ekagra account or server. | None (it uses the Mac's iCloud sign-in) |
| Notifications | Only if you choose Break alert → Notification. Permission is asked the first time one is needed, not at launch. | Yes, once |
| Keyboard shortcuts | System hot-key service (`RegisterEventHotKey`). It doesn't read other keystrokes, so it needs no Accessibility or Input Monitoring permission. | None |
| Open at login | Off by default. Turned on in Settings through `SMAppService`, and listed in System Settings → General → Login Items, where it can be turned off. | macOS may ask you to approve it |
| Screen | The full-screen break is an ordinary window above other apps. It doesn't record the screen. Esc or Skip always closes it. | None |
| Camera and microphone capture, location, contacts | Not used. No usage strings are declared, because none are needed. | — |

- **Privacy manifest:** `apple/Resources/PrivacyInfo.xcprivacy` is copied into the app. It declares no tracking and no data collection. The manifest lists preferences (CA92.1), sync file timestamps (C617.1), and system uptime for click timing (35F9.1).
- **Smart Breaks** checks whether audio input or a camera is active without capturing audio or video. Optional idle pause reads time since input events.
- **Backup privacy** Manual exports can use an AES-256-GCM envelope with a random salt and a password-derived key (PBKDF2-HMAC-SHA256, 600,000 iterations). The password is never saved. Older versions cannot open protected backups. Unprotected exports and folder sync use readable JSON.
- **Retention** Turning off sync leaves existing archives in the selected folder. Remove unwanted copies from that folder, backup destinations and any provider trash or version history.
- **Release checks** Before public distribution, review encryption export declarations, confirm the shipped entitlements and privacy manifest, check third-party dependencies, and complete signing and notarization. VM URL hooks are compiled only into test builds.

## Entitlements

| File | Used by | Contains |
|---|---|---|
| `apple/Resources/Ekagra.entitlements` | `bundle.sh` with no identity: ad-hoc, for local and VM testing | App Sandbox, user-selected files (read-write), app-scoped bookmarks |
| `apple/Resources/Ekagra-Distribution.entitlements` | `bundle.sh` with `SIGN_IDENTITY` | App Sandbox, user-selected files (read-write), app-scoped bookmarks, network client, iCloud (CloudKit, container `iCloud.com.king.ekagra`), push (`aps-environment`) |

iCloud entitlements are restricted: macOS refuses to launch an app that claims them without a matching provisioning profile. Ad-hoc builds therefore leave them out. In those builds Settings offers only Off and Folder sync.

## Releasing outside the App Store (Developer ID)

1. Apple Developer Program (paid team). In the developer portal:
   - Register the App ID `com.king.ekagra` with iCloud (CloudKit) and Push Notifications.
   - Create the container `iCloud.com.king.ekagra`.
   - Create a Developer ID provisioning profile for the App ID.
2. In CloudKit Console, deploy the schema to Production after a development run has created the `CD_FocusRecord` record type.
3. Build and sign (from `apple/`):
   ```bash
   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" PROFILE=Ekagra.provisionprofile VERSION=0.2.0 BUILD=2 ./scripts/bundle.sh
   ```
4. Notarize, staple and zip, also from `apple/` (stores credentials once with `notarytool store-credentials`):
   ```bash
   NOTARY_PROFILE=ekagra-notary ./scripts/notarize.sh
   ```
5. Check it on a clean Mac or VM: Gatekeeper opens it without warnings, and sync works when signed in to iCloud.

## Releasing on the Mac App Store

The app is already sandboxed and has a privacy manifest. On top of that it needs:
- an Xcode project or archive, with "Apple Distribution" signing and a Mac App Store provisioning profile
- App Store Connect metadata, including App Privacy: "Data Not Collected"
- screenshots (the VM scripts can produce them)
- a review note explaining the full-screen break: it can always be dismissed, and the user turns it on

Two review details:
- Guideline 2.4.5 asks that Mac apps don't auto-launch without consent. Ekagra's Open at login stays off until the user turns it on.
- Full-screen windows must not trap the user, and Esc always works.

## Apple guidelines check (2026-11-22)

Checked against the Human Interface Guidelines (The menu bar → Menu bar extras; Accessibility), App Review Guideline 2.4.5, and the Energy Efficiency Guide for Mac Apps (Timers).

| Guidance | Ekagra |
|---|---|
| Menu bar extra uses a template symbol that adapts to light, dark and selected menu bars | Yes: the glyph is a template image. |
| "Display a menu — not a popover", unless the feature is too complex for a menu | Deliberate exception: a click opens the panel (timer graphic, label field, Today strip). A right-click opens a real menu with every command. |
| Don't rely on the menu bar extra being visible: the system can hide it | Opening Ekagra again from Finder, Spotlight or Launchpad shows Settings. The global shortcut ⌃⌥E opens the panel. |
| Let people decide whether the extra is in the menu bar | It's a menu-bar-only app, so the extra is the app. People can Quit from its menu. If the extra is hidden, opening the app again still reaches it (row above). |
| Increase Contrast: provide a higher-contrast scheme | With Increase Contrast on, the custom themes show as High Contrast. Apple Glass uses system materials and colours, which adapt by themselves. |
| Reduce Transparency | Glass surfaces become solid. |
| Reduce Motion | Only short fades are used, which Apple lists as the alternative to motion. There's no zooming, sliding or repeating animation. |
| Don't convey information with colour alone | Focus and break differ in glyph, label ("Focus" / "Short break") and colour. |
| VoiceOver | Controls have labels; the timer reads "24:10 left"; sliders can be adjusted. |
| Keyboard alone | The panel has arrow, Return and Esc keys; Space starts. Settings controls are buttons; the dot sliders take keyboard focus and arrow keys. |
| Don't override system shortcuts | The default shortcuts use ⌃⌥, and the recorder flags combos that are already taken. |
| 2.4.5(i) sandbox | Yes. |
| 2.4.5(ii) single bundle, no installer | Yes. |
| 2.4.5(iii) no launch at login without consent; nothing keeps running after Quit; no Dock or desktop icons added | Open at login is off until turned on. There are no helper processes. |
| 2.4.5(iv)–(vii) no downloaded code, root, licence screen or own updater | None. |
| 2.4.5(viii) current OS, no deprecated technologies | Runs on macOS 27. The hot keys use `RegisterEventHotKey`, which is old Carbon API but not marked deprecated; it is still the only way to get global shortcuts without the Accessibility permission. |
| 2.4.5(ix) localizations in the one bundle | English only so far. SwiftUI text literals are localizable keys, but there's no string catalog yet. |
| Timers: avoid high-frequency timers while idle; tolerance ≥ 10% | Adaptive one-shot timer, normally 1 Hz with visible seconds. No countdown ticks when paused or idle. |
| Privacy manifest required-reason APIs | UserDefaults, file timestamps and system uptime. |

## Interface check against the HIG (2026-11-22)

Pages checked: Settings, Menus, Buttons, Windows, Panels, Popovers, Alerts, Notifications, Toggles, Segmented controls, Typography, Charts, Writing.

| Guidance | Ekagra |
|---|---|
| Settings opens with ⌘, from the menu | Yes — from both the standard macOS app menu (`Ekagra → Settings…`) and the right-click menu. |
| Standard macOS menu bar & shortcuts when windows are open | Fixed (2026-11-25): full `Ekagra`, `Edit`, and `Window` menus with `⌘,`, `⌘Y`, `⌘W`, `⌘M`, `⌘H`, `⌘Q`, and Edit responder shortcuts. Dock icon appears while Settings/History is open and hides again when closed. |
| Concentric traffic lights (Close / Minimize / Zoom) & non-scrolling titlebar | Fixed (2026-11-25): Settings and History use `.unified` `NSToolbar` (52 pt titlebar) so traffic lights sit concentrically inside the rounded window corners, aligned with the centered window title above scrolled content. |
| Dim the Settings window's minimize and zoom buttons | Fixed: Settings dims Minimize & Zoom (resizable vertically within `540×480`…`640×1000`); History dims Zoom. Both remember their window position via `setFrameAutosaveName`. |
| Consistent UI across themes | Fixed (2026-11-25): Apple Glass uses the same unified Settings, History, Panel, and Menu layout as every other theme, restyling live in place with Liquid Glass materials and system colours. |
| Respect system settings; don't duplicate them | Deliberate exception: Appearance (System / Light / Dark) is per app, because some themes are designed for one mode. It defaults to System. |
| Menus: title-style capitalization, no articles | Fixed: "Skip to Break", "Restart Interval", "Add 5 Minutes". |
| Menus: icons for all items in a group or none | Fixed. Read-only lines (Today, sync) form their own group without icons. |
| Don't repurpose standard shortcuts | Fixed. Start/Pause used ⌘P (Print); the menu now shows the global shortcut. ⌘Y opens History, which matches its standard meaning (Show History). |
| Ellipsis when more input follows | "History…", "Settings…", "Choose…", "Export…", "Import…", "Open Login Items…". |
| One capitalization style, applied consistently | Fixed. Buttons are title case everywhere ("Start Break", "End Break Early", "Not Yet"), as in the Settings window. Settings row labels stay in sentence case, as in System Settings. |
| Buttons have a pressed state; the primary action is prominent and answers Return | Yes: themed buttons dim when pressed. Start Break / Start Focus are the default action. |
| Alerts: not for information only, never "OK" for a choice | Fixed. Export and Import results show under the Backup row instead of in an alert. Errors and the Import choice remain alerts, with specific button titles. |
| Notifications: short, sentence case, no app name, actions | Yes: "Focus done" with Start Break and Skip Break. |
| Typography: ≥ 10 pt, no light weights, few typefaces | Yes: SF Pro and SF Mono only, 10 pt minimum, Regular to Bold. |
| Segmented controls: no more than 5–7 segments | Yes: Off/Folder, and Appearance with 3 (System / Light / Dark). The 7 timer styles use a chip grid. |
| Switches only in list rows; grouped-form inset dividers | Yes: switches only in grouped-form rows with 16 pt inset row dividers and a transparent glassy overlay scrollbar. |
| Charts: summarise the main message; bars start at zero | Yes: "Last 7 days" with the total above the bars, and a zero baseline. |
| Transient menu-bar panels dismiss on focus loss | Fixed (2026-11-25): `FloatingPanel` closes on `Esc`, outside click, and `resignKey()` (e.g. `⌘Tab`). |
| Popover arrow points at its source | The panel drops from the menu-bar item without an arrow, like Control Center and other system menu-bar panels. |

## Not verified yet

- The dot sliders with the keyboard alone, and the Increase Contrast switch, checked by eye in the VM.

- Running on real macOS 14 and 15. Builds compile against the 14 deployment target, and the VM tests ran on macOS 27 only. Testing needs a macOS 14 or 15 tart image.
- The Intel slice running. It builds and links, but the VM has no Rosetta and there's no Intel Mac here.
- Developer ID signing, notarization and CloudKit in production. These need the paid team.
- Moving history kept by sandbox-less builds before 0.1.0 into the container. Nobody outside testing has such data, so there's no migration plist.
