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

    func testResetCycleResetsRoundAndState() {
        let e = engine()
        var now = t0
        e.start(at: now)
        now += 1500
        _ = e.tick(at: now) // short break round 1
        _ = e.skip(at: now) // focus round 2
        XCTAssertEqual(e.round, 2)
        XCTAssertTrue(e.canResetCycle)
        e.resetCycle()
        XCTAssertEqual(e.round, 1)
        XCTAssertEqual(e.kind, .focus)
        XCTAssertEqual(e.phase, .ready)
        XCTAssertFalse(e.canResetCycle)
    }

    func testOvertimeModeCountsUpAndLogsFullDuration() {
        let e = engine { $0.overtimeMode = true; $0.headsUp = true }
        e.start(at: t0)
        // Heads-up is suppressed in overtime mode because focus won't auto-interrupt.
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1490)), [])
        // Crossing 00:00 enters .overtime instead of jumping to break.
        let hitZero = e.tick(at: t0.addingTimeInterval(1500))
        XCTAssertEqual(hitZero, [.focusOvertimeStarted])
        XCTAssertTrue(e.isOvertime)
        XCTAssertTrue(e.isRunning)
        XCTAssertFalse(e.canDelay)
        XCTAssertEqual(e.remaining(at: t0.addingTimeInterval(1634)), 0)
        XCTAssertEqual(e.overtimeElapsed(at: t0.addingTimeInterval(1634)), 134)
        // Additional ticks stay in overtime without re-emitting.
        XCTAssertEqual(e.tick(at: t0.addingTimeInterval(1634)), [])

        // Finishing via togglePause logs full focus + overtime duration and enters break.
        let done = e.togglePause(at: t0.addingTimeInterval(1634))
        XCTAssertEqual(done.count, 2)
        guard case .focusCompleted(let rec) = done[0] else { return XCTFail("missing completed focus") }
        XCTAssertEqual(rec.seconds, 1634)
        XCTAssertTrue(rec.countsAsInterval)
        XCTAssertEqual(done[1], .breakReady(.shortBreak))
        XCTAssertEqual(e.kind, .shortBreak)
        XCTAssertFalse(e.isOvertime)
    }

    func testOvertimeSkipSavesEarnedDurationAndClampsHugeOvertime() {
        let e = engine { $0.overtimeMode = true }
        e.start(at: t0)
        _ = e.tick(at: t0.addingTimeInterval(1500))
        XCTAssertTrue(e.isOvertime)
        // Skipping during overtime saves the session (clamped to HistoryRecord.maxSeconds).
        let done = e.skip(at: t0.addingTimeInterval(1500 + 200_000))
        guard case .focusCompleted(let rec) = done.first else { return XCTFail("expected completed focus") }
        XCTAssertEqual(rec.seconds, HistoryRecord.maxSeconds)
        XCTAssertEqual(done.last, .breakReady(.shortBreak))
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

    func testDotMatrixScalingPeakHourAndStreakDays() {
        XCTAssertEqual(HistoryMath.dotStepMinutes(maxMinutes: 120, rows: 10, candidates: [15, 20, 30, 45, 60]), 15)
        XCTAssertEqual(HistoryMath.dotStepMinutes(maxMinutes: 180, rows: 10, candidates: [15, 20, 30, 45, 60]), 20)
        XCTAssertEqual(HistoryMath.dotStepMinutes(maxMinutes: 420, rows: 10, candidates: [15, 20, 30, 45, 60]), 45)
        XCTAssertEqual(HistoryMath.dotStepMinutes(maxMinutes: 900, rows: 10, candidates: [15, 20, 30, 45, 60]), 90)

        XCTAssertEqual(HistoryMath.dotCount(minutes: 0, stepMinutes: 15, maxRows: 10), 0)
        XCTAssertEqual(HistoryMath.dotCount(minutes: 4, stepMinutes: 15, maxRows: 10), 1)
        XCTAssertEqual(HistoryMath.dotCount(minutes: 75, stepMinutes: 15, maxRows: 10), 5)
        XCTAssertEqual(HistoryMath.dotCount(minutes: 250, stepMinutes: 15, maxRows: 10), 10)

        let hours = [
            HourStat(hour: 9, focusCount: 2, minutes: 50),
            HourStat(hour: 14, focusCount: 2, minutes: 50),
            HourStat(hour: 16, focusCount: 1, minutes: 25),
        ]
        XCTAssertEqual(HistoryMath.peakHour(hours: hours)?.hour, 9)
        XCTAssertNil(HistoryMath.peakHour(hours: [HourStat(hour: 9, focusCount: 0, minutes: 0)]))

        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let today = cal.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let mins = [50, 0, 25, 50, 75, 0] // yesterday ends a 3-day active streak; today is 0 so far
        let days: [DayStat] = mins.enumerated().map { idx, m in
            let d = cal.date(byAdding: .day, value: -(mins.count - 1 - idx), to: today)!
            return DayStat(day: d, focusCount: m / 25, minutes: m)
        }
        let streakSet = HistoryMath.currentStreakDays(days: days, calendar: cal)
        XCTAssertEqual(streakSet.count, 3)
        XCTAssertTrue(streakSet.contains(cal.startOfDay(for: days[2].day)))
        XCTAssertTrue(streakSet.contains(cal.startOfDay(for: days[3].day)))
        XCTAssertTrue(streakSet.contains(cal.startOfDay(for: days[4].day)))
        XCTAssertFalse(streakSet.contains(cal.startOfDay(for: days[0].day)))
        XCTAssertFalse(streakSet.contains(cal.startOfDay(for: days[5].day)))
    }

    // MARK: Themes

    func testThemeDefaultsAndTimerFallback() {
        let s = EkagraSettings()
        XCTAssertEqual(s.theme, .aura)
        XCTAssertEqual(s.effectiveTimer, .halo)
    }

    func testOldSettingsWithoutThemeStillDecode() throws {
        let old = #"{"focusMinutes":30,"playSound":false}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(EkagraSettings.self, from: old)
        XCTAssertEqual(s.focusMinutes, 30)
        XCTAssertEqual(s.theme, .aura)
        XCTAssertEqual(s.appearance, .system)
        XCTAssertNil(s.timerStyle)
    }

    func testUnknownThemeFallsBackToDefault() throws {
        let future = #"{"theme":"neon","appearance":"dark","timerStyle":"hourglass"}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(EkagraSettings.self, from: future)
        XCTAssertEqual(s.theme, .aura)
        XCTAssertEqual(s.appearance, .dark)
        XCTAssertNil(s.timerStyle)
    }

    func testRemovedThemesFallBackToDefault() throws {
        for old in ["aurora", "appleGlass", "ink", "midnight", "forest", "porcelain", "highContrast", "ghatika"] {
            let data = #"{"theme":"\#(old)","timerStyle":"dial"}"#.data(using: .utf8)!
            let s = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(s.theme, .aura, old)
            XCTAssertNil(s.timerStyle, old)
            XCTAssertEqual(s.effectiveTimer, .halo, old)
        }
    }

    func testRemovedTimerStylesFallBackToDefault() throws {
        for old in ["dots", "ring", "bar", "quietDots", "leaves", "dial", "blocks", "water", "sunrise"] {
            let data = #"{"theme":"aura","timerStyle":"\#(old)"}"#.data(using: .utf8)!
            let s = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(s.theme, .aura, old)
            XCTAssertNil(s.timerStyle, old)
            XCTAssertEqual(s.effectiveTimer, .halo, old)
        }
    }

    func testThemeSettingsRoundTrip() throws {
        var s = EkagraSettings()
        s.theme = .aura; s.appearance = .light; s.timerStyle = .halo
        let back = try JSONDecoder().decode(EkagraSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testAppearanceChoiceFollowsSystemLightDark() {
        XCTAssertFalse(AppearanceChoice.light.isDark(systemDark: true))
        XCTAssertFalse(AppearanceChoice.system.isDark(systemDark: false))
        XCTAssertTrue(AppearanceChoice.system.isDark(systemDark: true))
        XCTAssertTrue(AppearanceChoice.dark.isDark(systemDark: false))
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
