import XCTest
@testable import EkagraCore

final class ArchiveTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_790_000_000)
    private func rec(_ offset: TimeInterval, _ secs: TimeInterval = 1500, label: String = "") -> HistoryRecord {
        HistoryRecord(start: t0.addingTimeInterval(offset), end: t0.addingTimeInterval(offset + secs), seconds: secs, label: label, countsAsInterval: true)
    }
    private let mac = EkagraArchive.Device(id: "A", name: "Studio")

    func testRoundTrip() throws {
        var s = EkagraSettings(); s.focusMinutes = 50; s.theme = .forest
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
        var mine = EkagraSettings(); mine.syncMethod = .folder
        var theirs = EkagraSettings(); theirs.syncMethod = .iCloud; theirs.theme = .ink
        let s = mine.adopting(theirs)
        XCTAssertEqual(s.syncMethod, .folder)
        XCTAssertEqual(s.theme, .ink)
    }

    func testOldICloudSwitchBecomesSyncMethod() throws {
        let on = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncWithICloud":true}"#.utf8))
        XCTAssertEqual(on.syncMethod, .iCloud)
        let off = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncWithICloud":false}"#.utf8))
        XCTAssertEqual(off.syncMethod, .off)
        let folder = try JSONDecoder().decode(EkagraSettings.self, from: Data(#"{"syncMethod":"folder"}"#.utf8))
        XCTAssertEqual(folder.syncMethod, .folder)
    }
}
