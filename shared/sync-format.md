# Sync and backup file, format 1

One JSON file format serves three things: **Export**, **Import**, and **folder sync**. Every edition reads and writes it the same way.

- Mac: `apple/Sources/EkagraCore/Archive.swift`
- Android: `android/core/src/main/kotlin/app/ekagra/core/Archive.kt`

## Shape

```json
{
  "app": "Ekagra",
  "format": 1,
  "savedAt": "2026-11-20T12:00:00Z",
  "device": { "id": "UUID", "name": "Studio" },
  "settings": { "focusMinutes": 25, "theme": "aurora", "...": "..." },
  "settingsChangedAt": "2026-11-20T08:00:00Z",
  "history": [
    { "start": "2026-11-20T09:00:00Z", "end": "2026-11-20T09:25:00Z",
      "seconds": 1500, "label": "Essay", "countsAsInterval": true }
  ]
}
```

| Field | Notes |
|---|---|
| Dates | ISO 8601, whole seconds, UTC with `Z`. No fractions: the Mac's reader rejects them. |
| `app`, `format` | A reader refuses a file whose `app` isn't `Ekagra` ("not an Ekagra backup"). It also refuses a `format` above the one it knows ("made by a newer Ekagra"). |
| `settings` | Optional; a history-only export leaves it out. Readers fill missing keys with their own defaults. Unknown enum values, such as a removed theme, fall back to the default. |
| `settingsChangedAt` | When the settings were last changed by hand, on that device. |
| `history[].seconds` | Focus length in seconds (a number). |

## Rules

- **Same record:** two records are the same when their key `<start epoch seconds, rounded>/<seconds, rounded>` matches. Merging skips existing keys, duplicates within the file, and records with zero length or `end` before `start`.
- **Settings:** in folder sync, the newest `settingsChangedAt` among the other devices' files wins, but only if it is newer than this device's own.
- **Device-only settings are never taken from another device:**
  - `syncMethod`
  - `breakAlert` (phones have no full-screen break)
  - Mac only: `shortcuts`, `menuBarDisplay`, `soundName`
- **Folder sync:** each device writes only its own file, `<folder>/Ekagra Sync/<Name>-<first 8 of id>.ekagra.json`, and reads the others. No device ever edits another's file, so the cloud drive never has to merge two writes to one file.
- **What never syncs:** the interval running right now. Each device runs its own timer.

## Changing the format

- Adding an optional field doesn't need a new format number: old readers ignore unknown keys.
- Anything an old reader would get wrong raises `format`, and both editions' readers must be updated together.
- Add a fixture to `fixtures/` for each new case, and test it on both sides.
