import AppKit
import Combine
import EkagraCore
import SwiftUI

/// The single source of truth for the UI: wraps the timer engine, settings, history and sync status.
@MainActor
final class AppModel: ObservableObject {
    enum UIEvent { case headsUp, breakDue, breakOver }

    enum OverlayState: Equatable {
        case hidden
        case waiting(IntervalKind)   // break is due, not started
        case running(IntervalKind)   // break counting down
        case over                    // break ended, focus waits
    }

    let engine: TimerEngine
    let store: HistoryStore

    @Published private(set) var now = Date()
    @Published var settings: EkagraSettings { didSet { settingsChanged(oldValue) } }
    @Published var label: String = "" { didSet { engine.label = label } }
    @Published private(set) var today = DayStat(day: Date(), focusCount: 0, minutes: 0)
    @Published private(set) var week: [DayStat] = []
    @Published private(set) var previousWeekMinutes = 0
    /// Esc / Hide puts the full screen away; it comes back when the break state changes.
    @Published private(set) var overlayDismissed = false
    /// 5…1 while focus is about to start by itself after a break; nil otherwise.
    @Published private(set) var autoFocusCountdown: Int?
    /// Set from the heads-up card: when focus ends, skip the break and keep going.
    @Published var skipNextBreak = false

    var onEvent: ((UIEvent) -> Void)?
    var onOverlayChange: (() -> Void)?
    var onShortcutsChange: (() -> Void)?

    private var timer: Timer?
    /// True while settings arrive from another Mac, so they don't count as an edit here.
    private var applyingSynced = false
    private(set) lazy var sync = SyncController(model: self)
    private var lastOverlay: OverlayState = .hidden
    private static let settingsKey = "ekagra.settings.v1"

    init(store: HistoryStore) {
        self.store = store
        let saved = UserDefaults.standard.data(forKey: Self.settingsKey).flatMap { try? JSONDecoder().decode(EkagraSettings.self, from: $0) }
        let s = saved ?? EkagraSettings()
        self.settings = s
        self.engine = TimerEngine(settings: s)
        LookStore.shared.update(from: s)
        store.configure(sync: s.syncMethod == .iCloud)
        reloadHistory()
        retime()
    }

    /// Ticks 4 times a second (with 20% tolerance) only while an interval or the auto-start countdown is
    /// counting down; paused or idle, every 30 s, enough to roll Today over at midnight. Follows Apple's energy
    /// guidance: no high-frequency timer while idle, and a tolerance of at least 10%.
    private func retime() {
        let busy = engine.isRunning || autoFocusCountdown != nil
        let interval: TimeInterval = busy ? 0.25 : 30
        if let t = timer, t.isValid, t.timeInterval == interval { return }
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - Derived state

    var remaining: TimeInterval { engine.remaining(at: now) }
    var fractionLeft: Double { engine.fractionLeft(at: now) }
    var kind: IntervalKind { engine.kind }

    var overlayState: OverlayState {
        guard settings.breakAlert == .fullScreen else { return .hidden }
        if engine.kind.isBreak {
            if engine.phase == .ready, engine.justFinished == .focus { return .waiting(engine.kind) }
            if engine.phase != .ready { return .running(engine.kind) }
            return .hidden
        }
        if engine.phase == .ready, engine.justFinished?.isBreak == true { return .over }
        return .hidden
    }

    var overlayVisible: Bool { overlayState != .hidden && !overlayDismissed }

    var primaryTitle: String {
        switch engine.phase {
        case .ready: return engine.kind.isBreak ? "Start Break" : "Start"
        case .running: return "Pause"
        case .paused: return "Resume"
        }
    }

    /// What comes after the current interval, for the panel's "Next" tile.
    var nextMinutes: Int {
        guard !engine.kind.isBreak else { return settings.focusMinutes }
        return engine.nextBreakKind == .longBreak ? settings.longBreakMinutes : settings.shortBreakMinutes
    }
    var nextTitle: String { engine.kind.isBreak ? "focus" : engine.nextBreakKind.title.lowercased() }

    var roundText: String { "\(engine.round) of \(settings.roundsBeforeLongBreak)" }
    var roundsDone: Int { engine.kind == .focus ? engine.round - 1 : engine.round }

    // MARK: - Actions

    func toggle() { apply(engine.togglePause(at: Date())) }
    func skip() { apply(engine.skip(at: Date())) }
    func restart() { engine.restart(); refresh() }
    func delay() { if engine.delay(at: Date()) { overlayDismissed = false }; refresh() }
    func endBreakEarly() { apply(engine.endBreakEarly(at: Date())) }
    func startBreak() { if engine.kind.isBreak { apply(engine.start(at: Date()), userStartedBreak: true) } }
    func startFocus() { autoFocusCountdown = nil; if engine.kind == .focus, engine.phase == .ready { apply(engine.start(at: Date())) } }
    func cancelAutoFocus() { autoFocusCountdown = nil; refresh() }
    func hideOverlay() { overlayDismissed = true; onOverlayChange?() }

    // MARK: - Engine plumbing

    private var autoFocusTick: Date?

    private func tick() {
        now = Date()
        apply(engine.tick(at: now), refreshOnly: true)
        if let c = autoFocusCountdown, let t = autoFocusTick, now.timeIntervalSince(t) >= 1 {
            autoFocusTick = now
            if c <= 1 { startFocus() } else { autoFocusCountdown = c - 1 }
        }
        retime()
    }

    private func apply(_ events: [TimerEvent], refreshOnly: Bool = false, userStartedBreak: Bool = false) {
        for e in events {
            switch e {
            case .headsUp:
                onEvent?(.headsUp)
            case .focusCompleted(let rec):
                store.add(rec)
                reloadHistory()
                sync.historyAdded()
                playSound()
            case .breakReady, .breakStarted:
                if skipNextBreak {
                    skipNextBreak = false
                    apply(engine.skip(at: Date()))
                    return
                }
                if !userStartedBreak { onEvent?(.breakDue) }
            case .breakOver:
                playSound()
                if settings.autoStartFocus { autoFocusCountdown = 5; autoFocusTick = Date() }
                onEvent?(.breakOver)
            case .focusStarted:
                autoFocusCountdown = nil
            }
        }
        if !events.isEmpty || !refreshOnly { refresh() }
    }

    private func refresh() {
        now = Date()
        let state = overlayState
        if state != lastOverlay {
            // a new break state always shows the full screen again
            if !(state == .hidden) { overlayDismissed = false }
            lastOverlay = state
            onOverlayChange?()
        }
        objectWillChange.send()
        retime()
    }

    private func settingsChanged(_ old: EkagraSettings) {
        let s = settings.clamped()
        if s != settings { settings = s; return }
        engine.apply(s)
        LookStore.shared.update(from: s)
        if s.shortcuts != old.shortcuts { onShortcutsChange?() }
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: Self.settingsKey) }
        if s.syncMethod != old.syncMethod {
            store.configure(sync: s.syncMethod == .iCloud)
            reloadHistory()
            sync.methodChanged()
        }
        var edited = s; edited.syncMethod = old.syncMethod
        if edited != old, !applyingSynced { sync.settingsEdited() }
        refresh()
    }

    /// Settings that came from another Mac through folder sync.
    func applySynced(_ other: EkagraSettings) {
        let next = settings.adopting(other)
        guard next != settings else { return }
        applyingSynced = true
        settings = next
        applyingSynced = false
    }

    func reloadHistory() {
        let entries = store.entries(since: Calendar.current.date(byAdding: .day, value: -15, to: Date()) ?? Date())
        let twoWeeks = HistoryMath.lastDays(14, entries: entries, now: Date())
        week = Array(twoWeeks.suffix(7))
        previousWeekMinutes = twoWeeks.prefix(7).reduce(0) { $0 + $1.minutes }
        today = week.last ?? DayStat(day: Date(), focusCount: 0, minutes: 0)
    }

    private func playSound() {
        guard settings.playSound else { return }
        NSSound(named: NSSound.Name(settings.soundName))?.play()
    }
}
