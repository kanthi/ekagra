import XCTest
@testable import EkagraCore

/// Reads the files in `shared/fixtures/`, which the Android tests read too, so both editions
/// agree on the sync and backup format. Expectations are listed in `shared/fixtures/README.md`.
final class SharedFixtureTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EkagraCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .deletingLastPathComponent() // repo root
        return try Data(contentsOf: repo.appendingPathComponent("shared/fixtures/\(name)"))
    }

    func testPhoneArchive() throws {
        let a = try EkagraArchive.decode(try fixture("archive-v1-phone.json"))
        XCTAssertEqual(a.app, "Ekagra")
        XCTAssertEqual(a.format, 1)
        XCTAssertEqual(a.device, .init(id: "3f2a9c1e-phone", name: "Pixel"))
        XCTAssertEqual(a.history.count, 4)

        let added = ArchiveMerge.newRecords(a.history, existingKeys: [])
        XCTAssertEqual(added.map(\.key), ["1795165200/1500", "1795168800/720"])

        let s = try XCTUnwrap(a.settings)
        XCTAssertEqual([s.focusMinutes, s.shortBreakMinutes, s.longBreakMinutes, s.roundsBeforeLongBreak], [40, 8, 20, 3])
        XCTAssertEqual(s.theme, .forest)
        let d = EkagraSettings()
        XCTAssertEqual(s.breakAlert, d.breakAlert)
        XCTAssertEqual(s.shortcuts, d.shortcuts)

        var mine = EkagraSettings(); mine.syncMethod = .off; mine.breakAlert = .notification
        mine.setShortcut(nil, for: .toggle); mine.menuBarDisplay = .timeOnly; mine.soundName = "Ping"
        let adopted = mine.adopting(s)
        XCTAssertEqual(adopted.focusMinutes, 40)
        XCTAssertEqual(adopted.theme, .forest)
        XCTAssertEqual(adopted.syncMethod, .off)
        XCTAssertEqual(adopted.breakAlert, .notification)
        XCTAssertEqual(adopted.shortcuts, mine.shortcuts)
        XCTAssertEqual(adopted.menuBarDisplay, .timeOnly)
        XCTAssertEqual(adopted.soundName, "Ping")
    }
}
