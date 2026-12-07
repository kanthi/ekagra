# Fixtures

Files every edition's tests read, so the Mac, iPhone and Android builds agree on the same bytes.

## `archive-v1-phone.json`

A sync file as an Android phone would write it. It leaves out Mac-only settings (shortcuts, menu-bar display, sound name), which readers fill with their defaults.

Every reader must get:

| Check | Expected |
| --- | --- |
| `app`, `format` | `Ekagra`, `1` |
| Device | `3f2a9c1e-phone`, `Pixel` |
| Records in the file | 4 |
| New records when merged into an empty history | 2 (one duplicate, one zero-length record dropped) |
| Keys of the new records | `1795165200/1500`, `1795168800/720` |
| Settings | focus 40, short 8, long 20, rounds 3, legacy theme `forest` (falls back to `aura`) |
| Settings missing from the file | the defaults (focus alert full screen on Mac, notification on phones) |
| After adopting these settings | sync method, shortcuts, menu-bar display, break alert and sound stay as they were: they belong to each device |

Tests:

- Apple: `apple/Tests/EkagraCoreTests/SharedFixtureTests.swift`
- Android: `android/core/src/test/kotlin/app/ekagra/core/SharedFixtureTest.kt`
