import Foundation

/// One finished focus stretch as stored in history (SwiftData mirrors these fields).
public struct FocusEntry: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var seconds: TimeInterval
    public var label: String
    public var countsAsInterval: Bool

    public init(start: Date? = nil, end: Date, seconds: TimeInterval, label: String = "", countsAsInterval: Bool) {
        let clamped = seconds.isFinite && seconds > 0 ? min(seconds, HistoryRecord.maxSeconds) : 0
        self.start = start ?? end.addingTimeInterval(-clamped)
        self.end = end
        self.seconds = seconds
        self.label = label
        self.countsAsInterval = countsAsInterval
    }
}

public struct DayStat: Equatable, Sendable {
    public var day: Date
    public var focusCount: Int
    public var minutes: Int

    public init(day: Date, focusCount: Int, minutes: Int) {
        self.day = day; self.focusCount = focusCount; self.minutes = minutes
    }
}

public struct HourStat: Equatable, Sendable {
    public var hour: Int
    public var focusCount: Int
    public var minutes: Int

    public init(hour: Int, focusCount: Int, minutes: Int) {
        self.hour = hour; self.focusCount = focusCount; self.minutes = minutes
    }
}

public struct MonthStat: Equatable, Sendable {
    public var month: Date
    public var focusCount: Int
    public var minutes: Int
    public var activeDays: Int

    public init(month: Date, focusCount: Int, minutes: Int, activeDays: Int) {
        self.month = month; self.focusCount = focusCount; self.minutes = minutes; self.activeDays = activeDays
    }
}

public struct StreakInfo: Equatable, Sendable {
    public var current: Int
    public var best: Int

    public init(current: Int, best: Int) {
        self.current = current; self.best = best
    }
}

public struct AllTimeSummary: Equatable, Sendable {
    public var totalMinutes: Int
    public var totalCount: Int
    public var activeDays: Int
    public var bestDay: DayStat?
    public var firstDay: Date?

    public init(totalMinutes: Int = 0, totalCount: Int = 0, activeDays: Int = 0, bestDay: DayStat? = nil, firstDay: Date? = nil) {
        self.totalMinutes = totalMinutes; self.totalCount = totalCount; self.activeDays = activeDays
        self.bestDay = bestDay; self.firstDay = firstDay
    }
}

public enum HistoryMath {
    private static func safeMinutes(_ seconds: TimeInterval) -> Int {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        let maxMinutesDouble = Double(Int.max / 2)
        return Int(min(max(seconds / 60, 0), maxMinutesDouble).rounded())
    }

    /// Raw seconds stay unrounded until each reporting period is complete.
    public struct DailyTotals: Sendable {
        private let calendar: Calendar
        private var buckets: [Date: (count: Int, seconds: TimeInterval)] = [:]
        private var totalSecs: TimeInterval = 0
        private var totalCount = 0

        public init(calendar: Calendar = .current) {
            self.calendar = calendar
        }

        fileprivate init(entries: [FocusEntry], calendar: Calendar) {
            self.init(calendar: calendar)
            for entry in entries {
                add(end: entry.end, seconds: entry.seconds, countsAsInterval: entry.countsAsInterval)
            }
        }

        @discardableResult
        public mutating func add(end: Date, seconds: TimeInterval, countsAsInterval: Bool) -> Date? {
            guard seconds.isFinite, seconds > 0 else { return nil }
            let day = calendar.startOfDay(for: end)
            let duration = min(seconds, HistoryRecord.maxSeconds)
            var bucket = buckets[day] ?? (0, 0)
            if countsAsInterval {
                bucket.count += 1
                totalCount += 1
            }
            bucket.seconds += duration
            totalSecs += duration
            buckets[day] = bucket
            return day
        }

        public func lastDays(_ days: Int, now: Date) -> [DayStat] {
            let today = calendar.startOfDay(for: now)
            return (0..<days).reversed().compactMap { offset in
                guard let d = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
                let b = buckets[d] ?? (0, 0)
                return DayStat(day: d, focusCount: b.0, minutes: safeMinutes(b.1))
            }
        }

        public func lastMonths(_ months: Int, now: Date) -> [MonthStat] {
            guard months > 0, let thisMonth = calendar.dateInterval(of: .month, for: now)?.start,
                  let first = calendar.date(byAdding: .month, value: 1 - months, to: thisMonth),
                  let end = calendar.date(byAdding: .month, value: 1, to: thisMonth) else { return [] }
            var monthly: [Date: (count: Int, seconds: TimeInterval, days: Int)] = [:]
            for (day, bucket) in buckets where day >= first && day < end {
                guard let month = calendar.dateInterval(of: .month, for: day)?.start else { continue }
                var b = monthly[month] ?? (0, 0, 0)
                b.count += bucket.count
                b.seconds += bucket.seconds
                b.days += 1
                monthly[month] = b
            }
            return (0..<months).reversed().compactMap { offset in
                guard let m = calendar.date(byAdding: .month, value: -offset, to: thisMonth) else { return nil }
                let b = monthly[m] ?? (0, 0, 0)
                return MonthStat(month: m, focusCount: b.count, minutes: safeMinutes(b.seconds), activeDays: b.days)
            }
        }

        public func streaks(now: Date) -> StreakInfo {
            let activeDays = buckets.keys
            guard !activeDays.isEmpty else { return StreakInfo(current: 0, best: 0) }
            let sorted = activeDays.sorted()
            var best = 1
            var run = 1
            for i in 1..<sorted.count {
                if let next = calendar.date(byAdding: .day, value: 1, to: sorted[i - 1]), next == sorted[i] {
                    run += 1
                    if run > best { best = run }
                } else {
                    run = 1
                }
            }
            let today = calendar.startOfDay(for: now)
            let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
            var current = 0
            var cursor: Date? = activeDays.contains(today) ? today : (yesterday.flatMap { activeDays.contains($0) ? $0 : nil })
            while let d = cursor, activeDays.contains(d) {
                current += 1
                cursor = calendar.date(byAdding: .day, value: -1, to: d)
            }
            return StreakInfo(current: current, best: best)
        }

        public func allTimeSummary() -> AllTimeSummary {
            let dayStats = buckets.lazy.map { DayStat(day: $0.key, focusCount: $0.value.0, minutes: safeMinutes($0.value.1)) }
            let best = dayStats.max { $0.minutes == $1.minutes ? $0.day < $1.day : $0.minutes < $1.minutes }
            let first = buckets.keys.min()
            return AllTimeSummary(totalMinutes: safeMinutes(totalSecs), totalCount: totalCount,
                                  activeDays: buckets.count, bestDay: best, firstDay: first)
        }
    }

    public static func lastDays(_ days: Int = 7, entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> [DayStat] {
        DailyTotals(entries: entries, calendar: calendar).lastDays(days, now: now)
    }

    public static func today(entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> DayStat {
        lastDays(1, entries: entries, now: now, calendar: calendar)[0]
    }

    /// 24 hourly buckets (0...23) for today, grouped by each entry's end hour.
    public static func hourly(entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> [HourStat] {
        let todayStart = calendar.startOfDay(for: now)
        var counts = Array(repeating: 0, count: 24)
        var secs = Array(repeating: 0.0, count: 24)
        for e in entries {
            guard e.seconds.isFinite, e.seconds > 0, calendar.startOfDay(for: e.end) == todayStart else { continue }
            let h = calendar.component(.hour, from: e.end)
            guard (0..<24).contains(h) else { continue }
            if e.countsAsInterval { counts[h] += 1 }
            secs[h] += min(e.seconds, HistoryRecord.maxSeconds)
        }
        return (0..<24).map { HourStat(hour: $0, focusCount: counts[$0], minutes: safeMinutes(secs[$0])) }
    }

    /// Today's completed focus stretches, newest first.
    public static func todaySessions(entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> [FocusEntry] {
        let todayStart = calendar.startOfDay(for: now)
        return entries
            .filter { $0.seconds.isFinite && $0.seconds > 0 && calendar.startOfDay(for: $0.end) == todayStart }
            .sorted { $0.end > $1.end }
    }

    public static func lastMonths(_ months: Int = 6, entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> [MonthStat] {
        DailyTotals(entries: entries, calendar: calendar).lastMonths(months, now: now)
    }

    public static func streaks(entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> StreakInfo {
        DailyTotals(entries: entries, calendar: calendar).streaks(now: now)
    }

    public static func allTimeSummary(entries: [FocusEntry], calendar: Calendar = .current) -> AllTimeSummary {
        DailyTotals(entries: entries, calendar: calendar).allTimeSummary()
    }

    /// Picks the smallest clean minutes-per-dot step so `maxMinutes` fits inside `rows`.
    public static func dotStepMinutes(maxMinutes: Int, rows: Int, candidates: [Int]) -> Int {
        let safeRows = max(1, rows)
        let target = max(1, maxMinutes)
        for step in candidates where step > 0 && step * safeRows >= target {
            return step
        }
        return max(candidates.last ?? 1, Int(ceil(Double(target) / Double(safeRows))))
    }

    /// Number of lit dots (`0...maxRows`) for a duration. Non-zero focus always lights at least 1 dot.
    public static func dotCount(minutes: Int, stepMinutes: Int, maxRows: Int) -> Int {
        guard minutes > 0, maxRows > 0 else { return 0 }
        let step = max(1, stepMinutes)
        let rounded = Int((Double(minutes) / Double(step)).rounded())
        return min(maxRows, max(1, rounded))
    }

    /// Hour with the highest focus minutes today (ties favor the earlier hour), or `nil` if none.
    public static func peakHour(hours: [HourStat]) -> HourStat? {
        hours
            .filter { $0.minutes > 0 }
            .max { a, b in a.minutes == b.minutes ? a.hour > b.hour : a.minutes < b.minutes }
    }

    /// Start-of-day dates inside `days` (oldest-first ending at today) that form the active streak.
    /// Keeps yesterday's streak alive when today has 0 minutes so far.
    public static func currentStreakDays(days: [DayStat], calendar: Calendar = .current) -> Set<Date> {
        guard !days.isEmpty else { return [] }
        var idx = days.count - 1
        if days[idx].minutes == 0 {
            guard idx > 0, days[idx - 1].minutes > 0 else { return [] }
            idx -= 1
        }
        var out = Set<Date>()
        var expected = calendar.startOfDay(for: days[idx].day)
        while idx >= 0 {
            let d = days[idx]
            let start = calendar.startOfDay(for: d.day)
            guard d.minutes > 0, start == expected else { break }
            out.insert(start)
            guard let prev = calendar.date(byAdding: .day, value: -1, to: expected) else { break }
            expected = prev
            idx -= 1
        }
        return out
    }

    /// "3 h 5 min", "45 min".
    public static func duration(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    /// "24:10" style countdown text.
    public static func clock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let clamped = min(seconds, Double(Int.max / 2))
        let s = max(0, Int(clamped.rounded(.up)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
