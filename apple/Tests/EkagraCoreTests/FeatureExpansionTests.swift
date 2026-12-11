import XCTest
@testable import EkagraCore

final class FeatureExpansionTests: XCTestCase {
    func testAllNewOptInFeaturesDefaultOff() {
        let s = EkagraSettings()
        XCTAssertEqual(s.soundscape, .off)
        XCTAssertEqual(s.soundscapeVolume, 0.35, accuracy: 0.001)
        XCTAssertTrue(s.soundscapeFadeOnBreak)
        XCTAssertFalse(s.breathingBreakHalo)
        XCTAssertFalse(s.notchPillEnabled)
        XCTAssertFalse(s.ghostHudEnabled)
        XCTAssertEqual(s.ghostHudOpacity, 0.35, accuracy: 0.001)
        XCTAssertFalse(s.ghostHudClickThrough)
        XCTAssertFalse(s.sessionTagsEnabled)
        XCTAssertFalse(s.calendarLoggingEnabled)
        XCTAssertFalse(s.obsidianAutoAppendEnabled)
        XCTAssertEqual(s.shortcutOnFocusStart, "")
        XCTAssertEqual(s.shortcutOnBreakStart, "")
        XCTAssertEqual(s.shortcutOnFocusComplete, "")
    }

    func testSoundscapeCategoriesCoverAmbientAndIndianInstruments() {
        XCTAssertEqual(SoundscapeKind.ambientCases.count, 6)
        XCTAssertEqual(SoundscapeKind.indianCases.count, 5)
        XCTAssertTrue(SoundscapeKind.ambientCases.allSatisfy { $0.category == .ambient })
        XCTAssertTrue(SoundscapeKind.indianCases.allSatisfy { $0.category == .indian })
        XCTAssertEqual(SoundscapeKind.off.category, .off)
        XCTAssertTrue(SoundscapeKind.indianCases.contains(.tanpuraDrone))
        XCTAssertTrue(SoundscapeKind.indianCases.contains(.bansuriFlute))
        XCTAssertTrue(SoundscapeKind.indianCases.contains(.sitarRaga))
        XCTAssertTrue(SoundscapeKind.indianCases.contains(.santoorMist))
        XCTAssertTrue(SoundscapeKind.indianCases.contains(.tablaTanpura))
    }

    func testCadencePresetsApplyAndMatch() {
        var s = EkagraSettings()
        XCTAssertTrue(CadencePreset.all[0].matches(s))
        let deep = CadencePreset.all.first { $0.id == "engineering" }!
        s.apply(preset: deep)
        XCTAssertEqual(s.focusMinutes, 50)
        XCTAssertEqual(s.shortBreakMinutes, 10)
        XCTAssertEqual(s.longBreakMinutes, 20)
        XCTAssertEqual(s.roundsBeforeLongBreak, 3)
        XCTAssertTrue(deep.matches(s))
    }

    func testClampingBoundsNewFieldsAndSanitizesShortcuts() {
        var s = EkagraSettings()
        s.soundscapeVolume = .nan
        s.ghostHudOpacity = 4.2
        s.shortcutOnFocusStart = "  Enable Work\nFocus  "
        s.shortcutOnBreakStart = String(repeating: "x", count: 160)
        let c = s.clamped()
        XCTAssertEqual(c.soundscapeVolume, 0.35, accuracy: 0.001)
        XCTAssertEqual(c.ghostHudOpacity, 0.95, accuracy: 0.001)
        XCTAssertEqual(c.shortcutOnFocusStart, "Enable Work Focus")
        XCTAssertEqual(c.shortcutOnBreakStart.count, 100)
    }

    func testAdoptingKeepsDeviceLocalHudAudioAndIntegrations() {
        var local = EkagraSettings()
        local.notchPillEnabled = true
        local.soundscape = .bansuriFlute
        local.calendarLoggingEnabled = true
        local.shortcutOnFocusStart = "My Mac Focus"

        var peer = EkagraSettings()
        peer.notchPillEnabled = false
        peer.soundscape = .brownNoise
        peer.calendarLoggingEnabled = false
        peer.shortcutOnFocusStart = "Other Mac"
        peer.breathingBreakHalo = true
        peer.sessionTagsEnabled = true

        let adopted = local.adopting(peer)
        XCTAssertTrue(adopted.notchPillEnabled)
        XCTAssertEqual(adopted.soundscape, .bansuriFlute)
        XCTAssertTrue(adopted.calendarLoggingEnabled)
        XCTAssertEqual(adopted.shortcutOnFocusStart, "My Mac Focus")
        XCTAssertTrue(adopted.breathingBreakHalo)
        XCTAssertTrue(adopted.sessionTagsEnabled)
    }

    func testSessionTagFormatterRoundTrip() {
        let full = SessionTagFormatter.format(tag: "#coding", intention: "Ship Indian focus synth")
        XCTAssertEqual(full, "#coding · Ship Indian focus synth")
        let parsed = SessionTagFormatter.parse(full)
        XCTAssertEqual(parsed.tag, "#coding")
        XCTAssertEqual(parsed.intention, "Ship Indian focus synth")

        let tagOnly = SessionTagFormatter.format(tag: "#study", intention: "   ")
        XCTAssertEqual(tagOnly, "#study")
        XCTAssertEqual(SessionTagFormatter.parse(tagOnly).tag, "#study")
        XCTAssertEqual(SessionTagFormatter.parse(tagOnly).intention, "")
    }

    func testHistoryExportCSVGuardsFormulaInjectionAndQuotesCommas() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_765_357_200) // 2025-12-10 09:00:00 UTC
        let end = start.addingTimeInterval(1500)
        let entry = FocusEntry(
            start: start,
            end: end,
            seconds: 1500,
            label: "#coding · =SUM(A1:A2), \"quoted\"",
            countsAsInterval: true
        )
        let csv = HistoryExport.csv(entries: [entry], calendar: cal)
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0], "date,start,end,minutes,tag,intention,counts_as_interval")
        XCTAssertTrue(lines[1].contains("\"#coding\""))
        XCTAssertTrue(lines[1].contains("\"'=SUM(A1:A2), \"\"quoted\"\"\""))
    }

    func testHistoryExportObsidianAppendCreatesAndDeduplicatesSection() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_765_357_200)
        let entry = FocusEntry(start: start, end: start.addingTimeInterval(1500), seconds: 1500, label: "#writing · Draft notes", countsAsInterval: true)
        let line = HistoryExport.markdownLine(for: entry, calendar: cal)
        XCTAssertTrue(line.contains("25m · #writing — Draft notes"))

        let existing = "# Daily Note\n\n## Tasks\n- [ ] Ship\n"
        let first = HistoryExport.appendMarkdownLine(line, to: existing)
        XCTAssertTrue(first.contains("### Ekagra Focus Log\n\(line)\n"))
        // Deduplicates exact line
        let second = HistoryExport.appendMarkdownLine(line, to: first)
        XCTAssertEqual(first, second)
    }
}
