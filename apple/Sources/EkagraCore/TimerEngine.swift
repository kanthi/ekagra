import Foundation

public enum IntervalKind: String, Codable, Sendable {
    case focus
    case shortBreak
    case longBreak

    public var isBreak: Bool { self != .focus }

    public var title: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        }
    }
}

public enum Phase: Equatable, Sendable {
    /// Not started. `remaining` equals `total`.
    case ready
    case running(endsAt: Date)
    case paused(remaining: TimeInterval)
    /// Focus reached 00:00 with overtime (Flowtime) enabled and counts up from `since`.
    case overtime(since: Date)
}

/// A finished stretch of focus, ready to be saved to history.
public struct CompletedFocus: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var seconds: TimeInterval
    public var label: String
    /// False for a +5 min extension: its minutes count, but it is not a new focus interval.
    public var countsAsInterval: Bool

    public init(start: Date, end: Date, seconds: TimeInterval, label: String, countsAsInterval: Bool) {
        self.start = start; self.end = end; self.seconds = seconds; self.label = label; self.countsAsInterval = countsAsInterval
    }
}

public enum TimerEvent: Equatable, Sendable {
    /// Focus ends in `secondsLeft` seconds. Fired once per focus stretch.
    case headsUp(secondsLeft: Int)
    /// Focus hit 00:00 with overtime mode enabled; counting up until the user finishes.
    case focusOvertimeStarted
    case focusCompleted(CompletedFocus)
    /// A break is due and waits for the user (auto-start off). The app shows the full screen or a notification.
    case breakReady(IntervalKind)
    /// A break began counting down (auto-start, or the user pressed Start Break).
    case breakStarted(IntervalKind)
    /// A break ended (or was ended early) and focus waits for the user.
    case breakOver
    case focusStarted
}

/// The Pomodoro state machine. Pure logic: the caller passes the time in, so it is testable and
/// survives sleep (a running interval is an end date, not a countdown).
public final class TimerEngine {
    /// Five minutes (scaled with `EkagraSettings.secondsPerMinute` in test runs).
    public static var delaySeconds: TimeInterval { 5 * EkagraSettings.secondsPerMinute }
    public static let maxDelaysPerBreak = 2
    public static let headsUpSeconds: TimeInterval = 10

    public var settings: EkagraSettings
    public var label: String = ""

    public private(set) var kind: IntervalKind = .focus
    public private(set) var phase: Phase = .ready
    public private(set) var total: TimeInterval
    /// Which focus interval of the cycle this is (or comes next), 1...roundsBeforeLongBreak.
    public private(set) var round: Int = 1
    public private(set) var delaysThisBreak: Int = 0
    /// The kind that just ended while nothing has started yet (drives "Break ready" / "Break's over" screens).
    public private(set) var justFinished: IntervalKind?
    /// Set while a +5 min extension runs; holds the break that waits after it.
    public private(set) var pendingBreak: IntervalKind?

    private var startedAt: Date?
    private var headsUpFired = false

    public init(settings: EkagraSettings = EkagraSettings()) {
        self.settings = settings.clamped()
        self.total = self.settings.seconds(for: .focus)
    }

    // MARK: - Reading

    public var isRunning: Bool {
        switch phase {
        case .running, .overtime: return true
        case .ready, .paused: return false
        }
    }
    public var isPaused: Bool { if case .paused = phase { return true } else { return false } }
    public var isOvertime: Bool { if case .overtime = phase { return true } else { return false } }
    public var canRestart: Bool { phase != .ready || pendingBreak != nil }
    public var canResetCycle: Bool { round > 1 || kind != .focus || justFinished != nil || phase != .ready || pendingBreak != nil }

    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .ready: return total
        case .paused(let r): return r
        case .running(let end): return max(0, end.timeIntervalSince(now))
        case .overtime: return 0
        }
    }

    /// Elapsed seconds past 00:00 while in `.overtime`, otherwise 0.
    public func overtimeElapsed(at now: Date) -> TimeInterval {
        guard case .overtime(let since) = phase else { return 0 }
        return max(0, now.timeIntervalSince(since))
    }

    /// 1 when the interval is full, 0 when it has run out.
    public func fractionLeft(at now: Date) -> Double {
        total > 0 ? remaining(at: now) / total : 0
    }

    public var canDelay: Bool {
        guard delaysThisBreak < Self.maxDelaysPerBreak else { return false }
        if kind == .focus, case .running = phase { return true }
        if kind.isBreak, phase == .ready, justFinished == .focus { return true }
        return false
    }

    /// The break that comes after the current focus interval.
    public var nextBreakKind: IntervalKind {
        if let p = pendingBreak { return p }
        return round >= settings.roundsBeforeLongBreak ? .longBreak : .shortBreak
    }

    // MARK: - Actions

    @discardableResult
    public func start(at now: Date) -> [TimerEvent] {
        guard phase == .ready else { return [] }
        if kind.isBreak { delaysThisBreak = 0 }
        phase = .running(endsAt: now.addingTimeInterval(total))
        startedAt = startedAt ?? now
        justFinished = nil
        headsUpFired = false
        return [kind.isBreak ? .breakStarted(kind) : .focusStarted]
    }

    public func pause(at now: Date) {
        guard case .running(let end) = phase else { return }
        phase = .paused(remaining: max(0, end.timeIntervalSince(now)))
    }

    public func resume(at now: Date) {
        guard case .paused(let r) = phase else { return }
        phase = .running(endsAt: now.addingTimeInterval(r))
    }

    public func togglePause(at now: Date) -> [TimerEvent] {
        switch phase {
        case .ready: return start(at: now)
        case .running: pause(at: now); return []
        case .paused: resume(at: now); return []
        case .overtime: return finishOvertime(at: now)
        }
    }

    /// Ends an active focus overtime stretch, records the full uninterrupted duration, and moves to Break.
    @discardableResult
    public func finishOvertime(at now: Date) -> [TimerEvent] {
        guard kind == .focus, case .overtime(let since) = phase else { return [] }
        let isExtension = pendingBreak != nil
        let extra = max(0, now.timeIntervalSince(since))
        let totalSeconds = min(HistoryRecord.maxSeconds, total + extra)
        let record = CompletedFocus(
            start: startedAt ?? since.addingTimeInterval(-total),
            end: now,
            seconds: totalSeconds,
            label: label,
            countsAsInterval: !isExtension
        )
        let next = nextBreakKind
        pendingBreak = nil
        return [.focusCompleted(record)] + moveToBreak(next, at: now)
    }

    /// Puts the current interval back to its full length, not running.
    public func restart() {
        if pendingBreak == nil { total = settings.seconds(for: kind) }
        phase = .ready
        startedAt = nil
        headsUpFired = false
    }

    /// Resets the entire cycle back to Focus round 1, ready to start.
    public func resetCycle() {
        round = 1
        delaysThisBreak = 0
        justFinished = nil
        pendingBreak = nil
        setUp(.focus)
    }

    /// Skips to the next interval. A skipped focus interval is not recorded.
    /// Skipping a break starts focus straight away (that is what people skipping a break want).
    @discardableResult
    public func skip(at now: Date) -> [TimerEvent] {
        if kind == .focus {
            if case .overtime = phase {
                return finishOvertime(at: now)
            }
            let wasExtension = pendingBreak != nil
            let next = nextBreakKind
            pendingBreak = nil
            if !wasExtension { /* skipped focus: nothing to record */ }
            return moveToBreak(next, at: now)
        } else {
            delaysThisBreak = 0
            finishBreakBookkeeping()
            setUp(.focus)
            return start(at: now)
        }
    }

    /// +5 min: more focus before the break. At most twice in a row for the same break.
    @discardableResult
    public func delay(at now: Date) -> Bool {
        guard canDelay else { return false }
        delaysThisBreak += 1
        if kind == .focus, case .running(let end) = phase {
            phase = .running(endsAt: end.addingTimeInterval(Self.delaySeconds))
            total += Self.delaySeconds
            headsUpFired = false
        } else {
            // The break was waiting: run a 5-minute extension of focus, then the same break.
            pendingBreak = kind
            kind = .focus
            total = Self.delaySeconds
            phase = .running(endsAt: now.addingTimeInterval(Self.delaySeconds))
            startedAt = now
            justFinished = nil
            headsUpFired = false
        }
        return true
    }

    /// Ends a running break now.
    @discardableResult
    public func endBreakEarly(at now: Date) -> [TimerEvent] {
        guard kind.isBreak, phase != .ready else { return [] }
        return finishBreak(at: now)
    }

    /// Call often (a few times a second). Returns what happened since the last call.
    public func tick(at now: Date) -> [TimerEvent] {
        guard case .running(let end) = phase else { return [] }
        let left = end.timeIntervalSince(now)
        var events: [TimerEvent] = []
        if kind == .focus, settings.headsUp, !settings.overtimeMode, !headsUpFired, left > 0, left <= Self.headsUpSeconds {
            headsUpFired = true
            events.append(.headsUp(secondsLeft: Int(left.rounded(.up))))
        }
        if left <= 0 {
            if kind == .focus, settings.overtimeMode {
                phase = .overtime(since: end)
                events.append(.focusOvertimeStarted)
            } else {
                events += kind == .focus ? finishFocus(at: now) : finishBreak(at: now)
            }
        }
        return events
    }

    /// New settings apply from the next interval. A ready (not started) interval picks up its new length now.
    public func apply(_ newSettings: EkagraSettings) {
        settings = newSettings.clamped()
        if phase == .ready, pendingBreak == nil { total = settings.seconds(for: kind) }
        if round > settings.roundsBeforeLongBreak { round = settings.roundsBeforeLongBreak }
    }

    // MARK: - Internals

    private func setUp(_ k: IntervalKind) {
        kind = k
        total = settings.seconds(for: k)
        phase = .ready
        startedAt = nil
        headsUpFired = false
    }

    private func finishFocus(at now: Date) -> [TimerEvent] {
        let isExtension = pendingBreak != nil
        let record = CompletedFocus(start: startedAt ?? now.addingTimeInterval(-total), end: now, seconds: total,
                                    label: label, countsAsInterval: !isExtension)
        let next = nextBreakKind
        pendingBreak = nil
        return [.focusCompleted(record)] + moveToBreak(next, at: now)
    }

    private func moveToBreak(_ next: IntervalKind, at now: Date) -> [TimerEvent] {
        setUp(next)
        justFinished = .focus
        if settings.autoStartBreaks {
            return start(at: now)
        }
        return [.breakReady(next)]
    }

    private func finishBreak(at now: Date) -> [TimerEvent] {
        let ended = kind
        finishBreakBookkeeping()
        setUp(.focus)
        justFinished = ended
        delaysThisBreak = 0
        // With autoStartFocus on, the app shows a 5-second cancellable countdown, then calls start(at:).
        return [.breakOver]
    }

    private func finishBreakBookkeeping() {
        if kind == .longBreak || round >= settings.roundsBeforeLongBreak { round = 1 } else { round += 1 }
    }
}
