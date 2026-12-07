import XCTest
@testable import EkagraCore

final class TimerEngineTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func engine(_ tweak: (inout EkagraSettings) -> Void = { _ in }) -> TimerEngine {
        var s = EkagraSettings()
        tweak(&s)
        return TimerEngine(settings: s)
    }

    func testStartsReadyWithFocusLength() {
        let e = engine()
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.phase, .ready)
        XCTAssertEqual(e.remaining(at: t0), 25 * 60)
    }

    func testHeadsUpFiresOnceTenSecondsBeforeTheEnd() {
        let e = engine()
        e.start(at: t0)
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1480)), [])
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1490)), [.headsUp(secondsLeft: 10)])
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1492)), [])
    }

    func testHeadsUpCanBeTurnedOff() {
        let e = engine { $0.headsUp = false }
        e.start(at: t0)
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1495)), [])
    }

    func testFocusEndRecordsAndWaitsForBreak() {
        let e = engine()
        e.label = "Spec"
        e.start(at: t0)
        let events = e.tick(at: t0.addingTimeInterval(1500))
        XCTAssertEqual(events.count, 2)
        guard case .focusCompleted(let rec) = events[0] else { return XCTFail("no record") }
        XCTAssertEqual(rec.seconds, 1500)
        XCTAssertEqual(rec.label, "Spec")
        XCTAssertTrue(rec.countsAsInterval)
        XCTAssertEqual(events[1], .breakReady(.shortBreak))
        XCTAssertEqual(e.kind, .shortBreak)
        XCTAssertEqual(e.phase, .ready)
    }

    func testAutoStartBreaks() {
        let e = engine { $0.autoStartBreaks = true }
        e.start(at: t0)
        let events = e.tick(at: t0.addingTimeInterval(1500))
        XCTAssertEqual(events.last, .breakStarted(.shortBreak))
        XCTAssertTrue(e.isRunning)
    }

    func testLongBreakAfterConfiguredRounds() {
        let e = engine { $0.roundsBeforeLongBreak = 2; $0.autoStartBreaks = true }
        var now = t0
        e.start(at: now); now += 1500; _ = e.tick(at: now)      // focus 1 -> short break
        XCTAssertEqual(e.kind, .shortBreak)
        now += 300; _ = e.tick(at: now)                         // break over
        e.start(at: now); now += 1500
        let ev = e.tick(at: now)                                // focus 2 -> long break
        XCTAssertEqual(ev.last, .breakStarted(.longBreak))
        now += 900; _ = e.tick(at: now)
        XCTAssertEqual(e.round, 1)
    }

    func testPauseHoldsTime() {
        let e = engine()
        e.start(at: t0)
        e.pause(at: t0.addingTimeInterval(100))
        XCTAssertEqual(e.remaining(at: t0.addingTimeInterval(5000)), 1400)
        e.resume(at: t0.addingTimeInterval(5000))
        XCTAssertEqual(e.remaining(at: t0.addingTimeInterval(5100)), 1300)
    }

    func testSkippedFocusIsNotRecorded() {
        let e = engine()
        e.start(at: t0)
        let ev = e.skip(at: t0.addingTimeInterval(60))
        XCTAssertEqual(ev, [.breakReady(.shortBreak)])
    }

    func testSkipBreakStartsFocus() {
        let e = engine()
        e.start(at: t0)
        _ = e.tick(at: t0.addingTimeInterval(1500))
        let ev = e.skip(at: t0.addingTimeInterval(1510))
        XCTAssertEqual(ev, [.focusStarted])
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.round, 2)
    }

    func testDelayLimitedToTwiceInARow() {
        let e = engine()
        e.start(at: t0)
        var now = t0.addingTimeInterval(1492)
        XCTAssertTrue(e.delay(at: now))                       // from the heads-up: 5 more minutes
        XCTAssertEqual(e.remaining(at: now), 308)
        now += 308
        _ = e.tick(at: now)                                   // focus (30 min) done, break waits
        XCTAssertEqual(e.kind, .shortBreak)
        XCTAssertTrue(e.delay(at: now))                       // from the full screen
        XCTAssertFalse(e.canDelay)
        XCTAssertFalse(e.delay(at: now))
        now += 300
        let ev = e.tick(at: now)                              // extension done, same break again
        guard case .focusCompleted(let rec) = ev.first else { return XCTFail("no record") }
        XCTAssertFalse(rec.countsAsInterval)
        XCTAssertEqual(rec.seconds, 300)
        XCTAssertEqual(ev.last, .breakReady(.shortBreak))
        XCTAssertFalse(e.canDelay)                            // still two used for this break
        e.start(at: now)                                      // take the break: counter resets
        XCTAssertEqual(e.delaysThisBreak, 0)
    }

    func testFirstFocusRecordIncludesDelay() {
        let e = engine()
        e.start(at: t0)
        XCTAssertTrue(e.delay(at: t0.addingTimeInterval(1495)))
        let ev = e.tick(at: t0.addingTimeInterval(1800))
        guard case .focusCompleted(let rec) = ev.first else { return XCTFail("no record") }
        XCTAssertEqual(rec.seconds, 1800)
        XCTAssertTrue(rec.countsAsInterval)
    }

    func testEndBreakEarly() {
        let e = engine { $0.autoStartBreaks = true }
        e.start(at: t0)
        _ = e.tick(at: t0.addingTimeInterval(1500))
        XCTAssertEqual(e.endBreakEarly(at: t0.addingTimeInterval(1560)), [.breakOver])
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.phase, .ready)
        XCTAssertEqual(e.justFinished, .shortBreak)
    }

    func testSettingsApplyToNextInterval() {
        let e = engine()
        e.start(at: t0)
        var s = e.settings; s.focusMinutes = 50
        e.apply(s)
        XCTAssertEqual(e.remaining(at: t0), 1500)             // running interval unchanged
        e.restart()
        XCTAssertEqual(e.remaining(at: t0), 3000)
    }

    func testSurvivesSleep() {
        let e = engine()
        e.start(at: t0)
        let ev = e.tick(at: t0.addingTimeInterval(4 * 3600))  // lid closed for hours
        XCTAssertEqual(ev.count, 2)
        XCTAssertEqual(e.kind, .shortBreak)
    }

    func testResetCycleRestoresFocusRoundOne() {
        let e = engine { $0.roundsBeforeLongBreak = 4 }
        XCTAssertFalse(e.canRestart)
        XCTAssertFalse(e.canResetCycle)

        e.start(at: t0)
        XCTAssertTrue(e.canRestart)
        XCTAssertTrue(e.canResetCycle)

        _ = e.tick(at: t0.addingTimeInterval(1500))
        _ = e.skip(at: t0.addingTimeInterval(1510))
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.round, 2)
        XCTAssertTrue(e.canResetCycle)

        e.resetCycle()
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.phase, .ready)
        XCTAssertEqual(e.round, 1)
        XCTAssertEqual(e.delaysThisBreak, 0)
        XCTAssertNil(e.justFinished)
        XCTAssertNil(e.pendingBreak)
        XCTAssertEqual(e.remaining(at: t0), 1500)
        XCTAssertFalse(e.canRestart)
        XCTAssertFalse(e.canResetCycle)
    }
}

final class HistoryMathTests: XCTestCase {
    func testLastSevenDaysOldestFirstWithZeros() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let entries = [
            FocusEntry(end: now, seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-60), seconds: 300, countsAsInterval: false),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 2), seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 9), seconds: 1500, countsAsInterval: true),
        ]
        let days = HistoryMath.lastDays(entries: entries, now: now, calendar: cal)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.last?.focusCount, 1)
        XCTAssertEqual(days.last?.minutes, 30)
        XCTAssertEqual(days[4].focusCount, 1)
        XCTAssertEqual(days.reduce(0) { $0 + $1.focusCount }, 2)
    }

    func testClockAndDuration() {
        XCTAssertEqual(HistoryMath.clock(1450.2), "24:11")
        XCTAssertEqual(HistoryMath.clock(0), "00:00")
        XCTAssertEqual(HistoryMath.duration(minutes: 475), "7 h 55 min")
        XCTAssertEqual(HistoryMath.duration(minutes: 45), "45 min")
    }

    func testHourlyMonthlyStreaksAndAllTimeSummary() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00:00 UTC
        let hourNow = cal.component(.hour, from: now)
        let entries = [
            FocusEntry(end: now, seconds: 1500, label: "Morning", countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-3600), seconds: 300, countsAsInterval: false),
            FocusEntry(end: now.addingTimeInterval(-86_400), seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 2), seconds: 3000, countsAsInterval: true),
            // Gap of 2 days, then a 4-day older streak
            FocusEntry(end: now.addingTimeInterval(-86_400 * 5), seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 6), seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 7), seconds: 1500, countsAsInterval: true),
            FocusEntry(end: now.addingTimeInterval(-86_400 * 8), seconds: 1500, countsAsInterval: true),
        ]

        let hourly = HistoryMath.hourly(entries: entries, now: now, calendar: cal)
        XCTAssertEqual(hourly.count, 24)
        XCTAssertEqual(hourly[hourNow].minutes, 25)
        XCTAssertEqual(hourly[hourNow].focusCount, 1)

        let sessions = HistoryMath.todaySessions(entries: entries, now: now, calendar: cal)
        XCTAssertEqual(sessions.count, 2)
        XCTAssertEqual(sessions.first?.label, "Morning")

        let streaks = HistoryMath.streaks(entries: entries, now: now, calendar: cal)
        XCTAssertEqual(streaks.current, 3)
        XCTAssertEqual(streaks.best, 4)

        let months = HistoryMath.lastMonths(6, entries: entries, now: now, calendar: cal)
        XCTAssertEqual(months.count, 6)
        XCTAssertEqual(months.last?.focusCount, 7)

        let summary = HistoryMath.allTimeSummary(entries: entries, calendar: cal)
        XCTAssertEqual(summary.totalCount, 7)
        XCTAssertEqual(summary.activeDays, 7)
        XCTAssertEqual(summary.bestDay?.minutes, 50)
    }

    // MARK: Themes

    func testThemeDefaultsAndTimerFallback() {
        var s = EkagraSettings()
        XCTAssertEqual(s.theme, .aurora)
        XCTAssertEqual(s.effectiveTimer, .dots)
        s.theme = .forest
        XCTAssertEqual(s.effectiveTimer, .leaves)
        s.timerStyle = .ring
        XCTAssertEqual(s.effectiveTimer, .ring)
    }

    func testOldSettingsWithoutThemeStillDecode() throws {
        let old = #"{"focusMinutes":30,"playSound":false}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(EkagraSettings.self, from: old)
        XCTAssertEqual(s.focusMinutes, 30)
        XCTAssertEqual(s.theme, .aurora)
        XCTAssertEqual(s.appearance, .system)
        XCTAssertNil(s.timerStyle)
    }

    func testUnknownThemeFallsBackToDefault() throws {
        let future = #"{"theme":"neon","appearance":"dark","timerStyle":"sundial"}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(EkagraSettings.self, from: future)
        XCTAssertEqual(s.theme, .aurora)
        XCTAssertEqual(s.appearance, .dark)
        XCTAssertNil(s.timerStyle)
    }

    func testRemovedThemesFallBackToDefault() throws {
        for old in ["ghatika", "usha", "instrument"] {
            let data = #"{"theme":"\#(old)","timerStyle":"dial"}"#.data(using: .utf8)!
            let s = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(s.theme, .aurora, old)
            XCTAssertEqual(s.timerStyle, .dial)
        }
    }

    func testLegacyAppleGlassDecodesAsGlass() throws {
        for raw in ["appleGlass", "glass"] {
            let data = #"{"theme":"\#(raw)"}"#.data(using: .utf8)!
            let s = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(s.theme, .glass, raw)
            XCTAssertEqual(s.effectiveTimer, .ring)
        }
        XCTAssertEqual(ThemeID.glass.title, "Glass")
    }

    func testRemovedTimerStylesFallBackToDefault() throws {
        for old in ["water", "sunrise"] {
            let data = #"{"theme":"forest","timerStyle":"\#(old)"}"#.data(using: .utf8)!
            let s = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(s.theme, .forest, old)
            XCTAssertNil(s.timerStyle, old)
        }
    }

    func testThemeSettingsRoundTrip() throws {
        var s = EkagraSettings()
        s.theme = .highContrast; s.appearance = .light; s.timerStyle = .blocks
        s.clockFont = .serif; s.appIcon = .meadow
        let back = try JSONDecoder().decode(EkagraSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testNewTimerStylesFontsAndIconsDecodeAndFallback() throws {
        for style in [TimerStyle.halo, .syncRing, .hourglass, .spheres] {
            var s = EkagraSettings()
            s.timerStyle = style
            s.clockFont = .condensed
            s.appIcon = .prismHourglass
            let back = try JSONDecoder().decode(EkagraSettings.self, from: JSONEncoder().encode(s))
            XCTAssertEqual(back.timerStyle, style)
            XCTAssertEqual(back.clockFont, .condensed)
            XCTAssertEqual(back.appIcon, .prismHourglass)
        }
        // Unknown future font/icon falls back cleanly without breaking decode
        let future = #"{"clockFont":"alien","appIcon":"hologram"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(EkagraSettings.self, from: future)
        XCTAssertNil(decoded.clockFont)
        XCTAssertEqual(decoded.appIcon, .glassDial)
    }

    func testMidnightIsAlwaysDark() {
        XCTAssertTrue(AppearanceChoice.light.isDark(systemDark: false, theme: .midnight))
        XCTAssertFalse(AppearanceChoice.system.isDark(systemDark: false, theme: .ink))
        XCTAssertTrue(AppearanceChoice.system.isDark(systemDark: true, theme: .ink))
        XCTAssertTrue(AppearanceChoice.dark.isDark(systemDark: false, theme: .forest))
    }

    // MARK: Shortcuts

    func testDefaultShortcuts() {
        let s = EkagraSettings()
        XCTAssertEqual(s.shortcut(for: .toggle)?.display, "⌃⌥Space")
        XCTAssertEqual(s.shortcut(for: .panel)?.keyCode, 14)
        XCTAssertNil(s.shortcut(for: .delay))
    }

    func testOldSettingsGetDefaultShortcuts() throws {
        let s = try JSONDecoder().decode(EkagraSettings.self, from: #"{"focusMinutes":25}"#.data(using: .utf8)!)
        XCTAssertEqual(s.shortcuts, EkagraSettings.defaultShortcuts)
    }

    func testClearedShortcutStaysCleared() throws {
        var s = EkagraSettings()
        s.setShortcut(nil, for: .toggle)
        let back = try JSONDecoder().decode(EkagraSettings.self, from: JSONEncoder().encode(s))
        XCTAssertNil(back.shortcut(for: .toggle))
        XCTAssertNotNil(back.shortcut(for: .panel))
    }

    func testReusingAComboMovesIt() {
        var s = EkagraSettings()
        let combo = s.shortcut(for: .skip)!
        s.setShortcut(combo, for: .delay)
        XCTAssertEqual(s.shortcut(for: .delay), combo)
        XCTAssertNil(s.shortcut(for: .skip))
    }
}
