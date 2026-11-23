# Ekagra for Android

Not being built yet: macOS comes first. This folder holds the structure so Android can start without moving anything.

| Path | What |
|---|---|
| `core/` | Pure Kotlin, no Android. The backup and sync file format (`Archive.kt`) and shared settings (`Settings.kt`), matching `apple/Sources/EkagraCore`. Its test reads `../shared/fixtures/`. |
| `app/` | Compose app shell (`com.king.ekagra`), a placeholder screen only. |

Versions follow the Khoop Android project: Gradle 9.9.2, AGP 9.5.1, Kotlin 2.4.21, compileSdk 37.1, minSdk 26.

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :core:test :app:assembleDebug
```

## How Android will differ from the Mac

- **No full-screen break.** A break is a notification, with an ongoing notification for the running timer.
- **No menu bar or global shortcuts.** Those settings are Mac-only. They are left out of Android's sync file and kept unchanged on a Mac that reads it.
- **Sync:** Off or Folder, with the folder picked through the Storage Access Framework. No iCloud. Export and Import use the same file.
- **No network permission.**
