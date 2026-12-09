import XCTest
@testable import EkagraCore

final class ArchiveTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_790_000_000)
    private func rec(_ offset: TimeInterval, _ secs: TimeInterval = 1500, label: String = "") -> HistoryRecord {
        HistoryRecord(start: t0.addingTimeInterval(offset), end: t0.addingTimeInterval(offset + secs), seconds: secs, label: label, countsAsInterval: true)
    }
    private let mac = EkagraArchive.Device(id: "A", name: "Studio")

    func testRoundTrip() throws {
        var s = EkagraSettings(); s.focusMinutes = 50; s.appearance = .dark; s.theme = .aura
        let a = EkagraArchive(savedAt: t0, device: mac, settings: s, settingsChangedAt: t0, history: [rec(0, label: "Essay"), rec(3600)])
        let back = try EkagraArchive.decode(try a.encoded())
        XCTAssertEqual(back, a)
    }

    func testRejectsOtherFilesAndNewerFormats() {
        XCTAssertThrowsError(try EkagraArchive.decode(Data(#"{"hello":1}"#.utf8))) { XCTAssertEqual($0 as? EkagraArchive.ReadError, .notEkagra) }
        XCTAssertThrowsError(try EkagraArchive.decode(Data("not json".utf8))) { XCTAssertEqual($0 as? EkagraArchive.ReadError, .notEkagra) }
        XCTAssertThrowsError(try EkagraArchive.decode(Data(#"{"app":"Ekagra","format":99}"#.utf8))) {
            XCTAssertEqual($0 as? EkagraArchive.ReadError, .newerFormat(99))
        }
    }

    func testNewRecordsSkipsDuplicatesAndBadRecords() {
        let existing = [rec(0)]
        let incoming = [rec(0), rec(0.3), rec(3600), rec(3600), rec(7200, 0)]
        let added = ArchiveMerge.newRecords(incoming, existingKeys: Set(existing.map(\.key)))
        XCTAssertEqual(added, [rec(3600)])
    }

    func testNewestSettingsWin() {
        var older = EkagraSettings(); older.focusMinutes = 30
        var newer = EkagraSettings(); newer.focusMinutes = 45
        let files = [
            EkagraArchive(savedAt: t0, device: mac, settings: older, settingsChangedAt: t0.addingTimeInterval(10), history: []),
            EkagraArchive(savedAt: t0, device: .init(id: "B", name: "Air"), settings: newer, settingsChangedAt: t0.addingTimeInterval(20), history: []),
        ]
        XCTAssertEqual(ArchiveMerge.newerSettings(than: t0, in: files)?.0.focusMinutes, 45)
        XCTAssertNil(ArchiveMerge.newerSettings(than: t0.addingTimeInterval(30), in: files))
        XCTAssertEqual(ArchiveMerge.newerSettings(than: nil, in: files)?.1, t0.addingTimeInterval(20))
    }

    func testAdoptingKeepsThisMacsSyncMethod() {
        var mine = EkagraSettings(); mine.syncMethod = .folder; mine.appearance = .dark
        var theirs = EkagraSettings(); theirs.syncMethod = .iCloud; theirs.appearance = .light; theirs.theme = .aura
        let s = mine.adopting(theirs)
        XCTAssertEqual(s.syncMethod, .folder)
        XCTAssertEqual(s.appearance, .light)
        XCTAssertEqual(s.theme, .aura)
    }

    func testLegacyThemeAndTimerStyleDecodeToAuraAndHalo() throws {
        let json = Data(#"{"theme":"forest","timerStyle":"dots"}"#.utf8)
        let decoded = try JSONDecoder().decode(EkagraSettings.self, from: json)
        XCTAssertEqual(decoded.theme, .aura)
        XCTAssertNil(decoded.timerStyle)
        XCTAssertEqual(decoded.effectiveTimer, .halo)
    }

    func testOldICloudSwitchBecomesSyncMethod() throws {
        let on = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncWithICloud":true}"#.utf8))
        XCTAssertEqual(on.syncMethod, .iCloud)
        let off = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncWithICloud":false}"#.utf8))
        XCTAssertEqual(off.syncMethod, .off)
        let folder = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncMethod":"folder"}"#.utf8))
        XCTAssertEqual(folder.syncMethod, .folder)
    }

    func testRejectsZeroAndNegativeFormats() {
        XCTAssertThrowsError(try EkagraArchive.decode(Data(#"{"app":"Ekagra","format":0}"#.utf8))) {
            XCTAssertEqual($0 as? EkagraArchive.ReadError, .notEkagra)
        }
        XCTAssertThrowsError(try EkagraArchive.decode(Data(#"{"app":"Ekagra","format":-5}"#.utf8))) {
            XCTAssertEqual($0 as? EkagraArchive.ReadError, .notEkagra)
        }
    }

    func testExtremeSecondsAndDatesNeverTrapAndAreRejected() {
        let huge = HistoryRecord(start: Date(timeIntervalSince1970: 1e30), end: Date(timeIntervalSince1970: 1e30), seconds: 1e30, label: "x", countsAsInterval: true)
        let nanRec = HistoryRecord(start: t0, end: t0.addingTimeInterval(60), seconds: .nan, label: "", countsAsInterval: true)
        let infRec = HistoryRecord(start: t0, end: t0.addingTimeInterval(60), seconds: .infinity, label: "", countsAsInterval: true)
        let overDay = HistoryRecord(start: t0, end: t0.addingTimeInterval(90_000), seconds: 90_000, label: "", countsAsInterval: true)
        let preEpoch = HistoryRecord(start: Date(timeIntervalSince1970: -100), end: Date(timeIntervalSince1970: 500), seconds: 600, label: "", countsAsInterval: true)
        let longLabel = HistoryRecord(start: t0, end: t0.addingTimeInterval(1500), seconds: 1500, label: String(repeating: "a", count: 1200), countsAsInterval: true)

        // Calling .key directly on extreme values must not trap.
        _ = huge.key
        _ = nanRec.key
        _ = infRec.key

        let merged = ArchiveMerge.newRecords([huge, nanRec, infRec, overDay, preEpoch, longLabel], existingKeys: [])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].label.count, HistoryRecord.maxLabelLength)
    }

    func testFutureSettingsTimestampIgnoredAndSmallSkewClamped() {
        var hijacked = EkagraSettings(); hijacked.focusMinutes = 99
        var skewed = EkagraSettings(); skewed.focusMinutes = 40
        let now = t0.addingTimeInterval(1000)
        let farFuture = EkagraArchive(savedAt: now, device: .init(id: "X", name: "Bad"),
                                      settings: hijacked, settingsChangedAt: now.addingTimeInterval(86_400 * 365), history: [])
        let slightSkew = EkagraArchive(savedAt: now, device: .init(id: "B", name: "Air"),
                                       settings: skewed, settingsChangedAt: now.addingTimeInterval(60), history: [])

        // Far-future timestamp alone is ignored completely.
        XCTAssertNil(ArchiveMerge.newerSettings(than: t0, in: [farFuture], now: now))

        // Slight clock skew within 5 minutes is accepted, with its timestamp clamped to `now`.
        let winner = ArchiveMerge.newerSettings(than: t0, in: [farFuture, slightSkew], now: now)
        XCTAssertEqual(winner?.0.focusMinutes, 40)
        XCTAssertEqual(winner?.1, now)
    }

    func testHistoryMathHandlesNonFiniteAndHugeSecondsSafely() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let entries = [
            FocusEntry(end: t0, seconds: .nan, countsAsInterval: true),
            FocusEntry(end: t0, seconds: .infinity, countsAsInterval: true),
            FocusEntry(end: t0, seconds: -500, countsAsInterval: true),
            FocusEntry(end: t0, seconds: 1e30, countsAsInterval: true),
        ]
        let day = HistoryMath.today(entries: entries, now: t0, calendar: cal)
        XCTAssertEqual(day.focusCount, 1)
        XCTAssertEqual(day.minutes, Int(HistoryRecord.maxSeconds / 60))
        XCTAssertEqual(HistoryMath.clock(.nan), "00:00")
        XCTAssertEqual(HistoryMath.clock(.infinity), "00:00")
        XCTAssertEqual(HistoryMath.clock(-5), "00:00")
        XCTAssertFalse(HistoryMath.clock(1e30).isEmpty)
    }

    func testNewSettingsClampingAndDeviceLocalAdoption() throws {
        // Older payloads without new fields decode safely to defaults.
        let legacy = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"focusMinutes":25}"#.utf8))
        XCTAssertEqual(legacy.overtimeMode, false)
        XCTAssertEqual(legacy.smartPauseOnCall, true)
        XCTAssertEqual(legacy.idlePauseMinutes, 0)
        XCTAssertEqual(legacy.soundVolume, 0.7)
        XCTAssertEqual(legacy.timerFont, .dotMatrix)

        let unknownFont = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"timerFont":"futureFont"}"#.utf8))
        XCTAssertEqual(unknownFont.timerFont, .dotMatrix)

        // Out-of-range values, NaN volume, unknown shortcut keys, and oversized strings are sanitized.
        var bad = EkagraSettings()
        bad.soundVolume = .nan
        bad.idlePauseMinutes = 999
        bad.soundName = String(repeating: "x", count: 200)
        bad.shortcuts["evil"] = KeyCombo(keyCode: 1, modifiers: 256, display: "⌘S")
        bad.shortcuts[ShortcutAction.toggle.rawValue] = KeyCombo(keyCode: 49, modifiers: 256, display: String(repeating: "A", count: 80))
        let clean = bad.clamped()
        XCTAssertEqual(clean.soundVolume, 0.7)
        XCTAssertEqual(clean.idlePauseMinutes, 30)
        XCTAssertEqual(clean.soundName.count, 64)
        XCTAssertNil(clean.shortcuts["evil"])
        XCTAssertEqual(clean.shortcuts[ShortcutAction.toggle.rawValue]?.display.count, 32)

        // Adopting remote settings keeps Mac-local controls while adopting shared workflow flags.
        var mine = EkagraSettings()
        mine.soundVolume = 0.4; mine.smartPauseOnCall = false; mine.idlePauseMinutes = 5; mine.overtimeMode = false
        var theirs = EkagraSettings()
        theirs.soundVolume = 1.0; theirs.smartPauseOnCall = true; theirs.idlePauseMinutes = 10; theirs.overtimeMode = true
        let merged = mine.adopting(theirs)
        XCTAssertEqual(merged.soundVolume, 0.4)
        XCTAssertEqual(merged.smartPauseOnCall, false)
        XCTAssertEqual(merged.idlePauseMinutes, 5)
        XCTAssertEqual(merged.overtimeMode, true)
    }
}
