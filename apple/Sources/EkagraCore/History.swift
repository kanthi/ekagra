import Foundation

/// One finished focus stretch as stored in history (SwiftData mirrors these fields).
public struct FocusEntry: Equatable, Sendable {
    public var end: Date
    public var seconds: TimeInterval
    public var countsAsInterval: Bool

    public init(end: Date, seconds: TimeInterval, countsAsInterval: Bool) {
        self.end = end; self.seconds = seconds; self.countsAsInterval = countsAsInterval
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

public enum HistoryMath {
    /// The last `days` calendar days ending today, oldest first. Days with nothing are included as zeros.
    public static func lastDays(_ days: Int = 7, entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> [DayStat] {
        let today = calendar.startOfDay(for: now)
        var buckets: [Date: (Int, TimeInterval)] = [:]
        for e in entries {
            let d = calendar.startOfDay(for: e.end)
            var b = buckets[d] ?? (0, 0)
            if e.countsAsInterval { b.0 += 1 }
            b.1 += e.seconds
            buckets[d] = b
        }
        return (0..<days).reversed().compactMap { offset in
            guard let d = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let b = buckets[d] ?? (0, 0)
            return DayStat(day: d, focusCount: b.0, minutes: Int((b.1 / 60).rounded()))
        }
    }

    public static func today(entries: [FocusEntry], now: Date, calendar: Calendar = .current) -> DayStat {
        lastDays(1, entries: entries, now: now, calendar: calendar)[0]
    }

    /// "3 h 5 min", "45 min".
    public static func duration(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    /// "24:10" style countdown text.
    public static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
