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

    /// Publishes every tick. Only the views that show the time observe it (through `Ticking` or directly),
    /// so Settings, History and the rest of the panel don't redraw once a second.
    @MainActor final class Clock: ObservableObject {
        @Published fileprivate(set) var now = Date()
    }
    let clock = Clock()
    /// Not published itself: a tick only reaches the views that observe `clock`.
    private(set) var now = Date() { didSet { clock.now = now } }
    @Published var settings: EkagraSettings { didSet { settingsChanged(oldValue) } }
    @Published var label: String = "" { didSet { engine.label = label } }
    @Published var activeSessionTag: String = "" { didSet { syncSessionLabel() } }
    @Published var sessionIntention: String = "" { didSet { syncSessionLabel() } }
    @Published private(set) var soundscapeMuted = false
    @Published private(set) var today = DayStat(day: Date(), focusCount: 0, minutes: 0)
    @Published private(set) var week: [DayStat] = []
    @Published private(set) var previousWeekMinutes = 0
    @Published private(set) var todayHours: [HourStat] = []
    @Published private(set) var todaySessions: [FocusEntry] = []
    @Published private(set) var monthDays: [DayStat] = []
    @Published private(set) var previousMonthMinutes = 0
    @Published private(set) var sixMonths: [MonthStat] = []
    @Published private(set) var streaks = StreakInfo(current: 0, best: 0)
    @Published private(set) var allTime = AllTimeSummary()
    /// True while the History window is open, so detailed stats refresh automatically on new focus/sync.
    var isHistoryOpen = false
    /// Esc / Hide puts the full screen away; it comes back when the break state changes.
    @Published private(set) var overlayDismissed = false
    /// 5…1 while focus is about to start by itself after a break; nil otherwise.
    @Published private(set) var autoFocusCountdown: Int?
    /// Set from the heads-up card: when focus ends, skip the break and keep going.
    @Published var skipNextBreak = false
    /// True when a full-screen break is waiting for an active call (mic/camera) to end.
    @Published private(set) var breakDeferredForCall = false
    /// True when focus was automatically paused due to keyboard/mouse inactivity.
    @Published private(set) var pausedForIdle = false

    var onEvent: ((UIEvent) -> Void)?
    var onOverlayChange: (() -> Void)?
    var onHudChange: (() -> Void)?
    var onShortcutsChange: (() -> Void)?

    private var timer: Timer?
    private var callCheckTimer: Timer?
    private var observers = Set<AnyCancellable>()
    private var displaysAsleep = false
    private var liveClockConsumers = 0
    /// True while settings arrive from another Mac, so they don't count as an edit here.
    private var applyingSynced = false
    private(set) lazy var sync = SyncController(model: self)
    private(set) lazy var integrations = WorkflowIntegrations(model: self)
    private var lastOverlay: OverlayState = .hidden
    private var lastOverlayVisible = false
    private static let settingsKey = "ekagra.settings.v1"
    private static let settingsEncoder = JSONEncoder()

    init(store: HistoryStore) {
        self.store = store
        let saved = UserDefaults.standard.data(forKey: Self.settingsKey).flatMap { try? JSONDecoder().decode(EkagraSettings.self, from: $0) }
        let s = saved ?? EkagraSettings()
        self.settings = s
        self.engine = TimerEngine(settings: s)
        LookStore.shared.update(from: s)
        store.configure(sync: s.syncMethod == .iCloud)
        reloadHistory()
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadHistory()
                self?.refresh()
            }
            .store(in: &observers)
        let ws = NSWorkspace.shared.notificationCenter
        ws.publisher(for: NSWorkspace.screensDidSleepNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.displaysAsleep = true
                self?.retime()
            }
            .store(in: &observers)
        ws.publisher(for: NSWorkspace.screensDidWakeNotification)
            .merge(with: ws.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.displaysAsleep = false
                self?.tick()
            }
            .store(in: &observers)
        retime()
    }

    /// Call while a transient UI surface showing live seconds (Panel, Menu, Heads-Up) is on screen.
    func beginLiveClock() {
        liveClockConsumers += 1
        if liveClockConsumers == 1 {
            now = Date()
            retime()
        }
    }

    func endLiveClock() {
        liveClockConsumers = max(0, liveClockConsumers - 1)
        if liveClockConsumers == 0 {
            retime()
        }
    }

    /// Adaptive timer scheduling for low battery usage:
    /// - 1 Hz aligned to whole-second boundaries when a clock is visible (Panel, Menu, Heads-Up, Break, or menu-bar time).
    /// - Sleeps cleanly until heads-up, idle check, or interval end when `menuBarDisplay == .glyphOnly` (full circle + dot) or displays are asleep.
    /// - Zero timer wake-ups when idle or paused.
    private func retime() {
        let delay: TimeInterval
        let tolerance: TimeInterval
        if autoFocusCountdown != nil {
            delay = 1
            tolerance = 0.05
        } else if engine.isOvertime {
            let activeVisibleClock = !displaysAsleep && (liveClockConsumers > 0 || settings.menuBarDisplay != .glyphOnly)
            if activeVisibleClock {
                let e = engine.overtimeElapsed(at: Date())
                var d = 1 - (e - e.rounded(.down)) + 0.005
                if d < 0.05 { d += 1 }
                delay = d
                tolerance = liveClockConsumers > 0 ? 0.05 : 0.15
            } else {
                timer?.invalidate()
                timer = nil
                return
            }
        } else if engine.isRunning {
            let r = engine.remaining(at: Date())
            let activeVisibleClock = !displaysAsleep && (liveClockConsumers > 0 || overlayVisible)
            let nearHeadsUp = engine.kind == .focus && settings.headsUp && !settings.overtimeMode && r <= TimerEngine.headsUpSeconds + 1
            let needsOneSecondTick = activeVisibleClock || (!displaysAsleep && (settings.menuBarDisplay != .glyphOnly || nearHeadsUp))
            if needsOneSecondTick {
                var d = r - r.rounded(.down) + 0.005
                if d < 0.05 { d += 1 }
                delay = d
                tolerance = activeVisibleClock ? 0.05 : 0.15
            } else {
                var nextDelay = max(0.05, r + 0.02)
                if engine.kind == .focus, settings.headsUp, !settings.overtimeMode, r > TimerEngine.headsUpSeconds {
                    nextDelay = min(nextDelay, max(0.05, r - TimerEngine.headsUpSeconds + 0.05))
                }
                if engine.kind == .focus, settings.idlePauseMinutes > 0 {
                    let threshold = TimeInterval(settings.idlePauseMinutes * 60)
                    let remainingIdle = max(2.0, threshold - SmartAwareness.idleSeconds() + 0.5)
                    nextDelay = min(nextDelay, remainingIdle)
                }
                if !displaysAsleep, engine.total > 0 {
                    let steps = Double(Glyph.arcSteps)
                    let f = min(1, max(0, r / engine.total))
                    let curStep = Int((f * steps).rounded())
                    if curStep > 0 {
                        let nextFrac = max(0, (Double(curStep) - 0.5) / steps)
                        let nextRemaining = nextFrac * engine.total
                        let glyphStepDelay = max(1.0, r - nextRemaining + 0.05)
                        nextDelay = min(nextDelay, glyphStepDelay)
                    }
                }
                delay = nextDelay
                tolerance = min(1.0, max(0.15, delay * 0.08))
            }
        } else {
            timer?.invalidate()
            timer = nil
            return
        }
        let fire = Date(timeIntervalSinceNow: delay)
        // already set for about the same moment (refresh() calls this often)
        if let t = timer, t.isValid,
           abs(t.fireDate.timeIntervalSince(fire)) < 0.02,
           abs(t.tolerance - tolerance) < 0.02 { return }
        timer?.invalidate()
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = tolerance
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - Derived state

    var remaining: TimeInterval { engine.remaining(at: now) }
    var overtimeElapsed: TimeInterval { engine.overtimeElapsed(at: now) }
    var isOvertime: Bool { engine.isOvertime }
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

    var overlayVisible: Bool { overlayState != .hidden && !overlayDismissed && !breakDeferredForCall }

    var primaryTitle: String {
        switch engine.phase {
        case .ready: return engine.kind.isBreak ? "Start Break" : "Start"
        case .running: return "Pause"
        case .paused: return "Resume"
        case .overtime: return "Take Break"
        }
    }

    var roundText: String { "\(engine.round) of \(settings.roundsBeforeLongBreak)" }
    var roundsDone: Int { engine.kind == .focus ? engine.round - 1 : engine.round }

    // MARK: - Actions

    func toggle() {
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        apply(engine.togglePause(at: Date()))
    }
    func skip() {
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        apply(engine.skip(at: Date()))
    }
    func restart() {
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        engine.restart()
        refresh()
    }
    func resetCycle() {
        skipNextBreak = false
        autoFocusCountdown = nil
        overlayDismissed = false
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        engine.resetCycle()
        refresh()
    }
    func resetSettings() {
        let syncMethod = settings.syncMethod
        var fresh = EkagraSettings()
        fresh.syncMethod = syncMethod
        settings = fresh
    }
    func applyPreset(_ preset: CadencePreset) {
        var next = settings
        next.apply(preset: preset)
        settings = next
    }
    func toggleSoundscapeMute() {
        soundscapeMuted.toggle()
        AmbientSoundEngine.shared.sync(model: self)
    }
    private func syncSessionLabel() {
        let formatted = SessionTagFormatter.format(tag: activeSessionTag, intention: sessionIntention)
        if label != formatted { label = formatted }
    }
    func syncAmbientAudio() {
        AmbientSoundEngine.shared.sync(model: self)
    }
    func delay() {
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        if engine.delay(at: Date()) { overlayDismissed = false }
        refresh()
    }
    func endBreakEarly() {
        clearCallDeferral(resumeDeferredBreak: false)
        apply(engine.endBreakEarly(at: Date()))
    }
    func startBreak() {
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        if engine.kind.isBreak {
            if engine.isPaused {
                engine.resume(at: Date())
                overlayDismissed = false
                refresh()
            } else {
                apply(engine.start(at: Date()), userStartedBreak: true)
            }
        }
    }
    func startFocus() {
        autoFocusCountdown = nil
        pausedForIdle = false
        clearCallDeferral(resumeDeferredBreak: false)
        if engine.kind == .focus, engine.phase == .ready { apply(engine.start(at: Date())) }
    }
    func cancelAutoFocus() { autoFocusCountdown = nil; refresh() }
    func hideOverlay() { overlayDismissed = true; onOverlayChange?(); retime() }

    // MARK: - Engine plumbing

    private var autoFocusTick: Date?

    private func tick() {
        now = Date()
        if settings.idlePauseMinutes > 0,
           engine.kind == .focus,
           case .running = engine.phase,
           SmartAwareness.idleSeconds() >= TimeInterval(settings.idlePauseMinutes * 60) {
            engine.pause(at: now)
            pausedForIdle = true
            refresh()
            return
        }
        apply(engine.tick(at: now), refreshOnly: true)
        if let c = autoFocusCountdown, let t = autoFocusTick, now.timeIntervalSince(t) >= 1 {
            autoFocusTick = now
            if c <= 1 { startFocus() } else { autoFocusCountdown = c - 1 }
        }
        retime()
    }

    private func apply(_ events: [TimerEvent], refreshOnly: Bool = false, userStartedBreak: Bool = false) {
        let callActive = settings.smartPauseOnCall && SmartAwareness.isCallActive()
        for e in events {
            switch e {
            case .headsUp:
                if !callActive { onEvent?(.headsUp) }
            case .focusOvertimeStarted:
                if !callActive { playSound() }
            case .focusCompleted(let rec):
                store.add(rec)
                reloadHistory()
                sync.historyAdded()
                integrations.onFocusCompleted(rec)
                if !(callActive && settings.breakAlert == .fullScreen) {
                    playSound()
                }
            case .breakReady, .breakStarted:
                if skipNextBreak {
                    skipNextBreak = false
                    apply(engine.skip(at: Date()))
                    return
                }
                if case .breakStarted = e {
                    integrations.onBreakStarted()
                }
                if !userStartedBreak, callActive, settings.breakAlert == .fullScreen {
                    if case .breakStarted = e { engine.pause(at: Date()) }
                    deferBreakForCall()
                } else if !userStartedBreak {
                    onEvent?(.breakDue)
                }
            case .breakOver:
                if !callActive { playSound() }
                if settings.autoStartFocus { autoFocusCountdown = 5; autoFocusTick = Date() }
                onEvent?(.breakOver)
            case .focusStarted:
                autoFocusCountdown = nil
                pausedForIdle = false
                integrations.onFocusStarted()
            }
        }
        if !events.isEmpty || !refreshOnly { refresh() }
    }

    /// Holds the full-screen Break while a microphone or camera is active, checking every 5 s until clear.
    private func deferBreakForCall() {
        breakDeferredForCall = true
        guard callCheckTimer == nil else { return }
        let t = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkCallEnded() }
        }
        t.tolerance = 1.0
        RunLoop.main.add(t, forMode: .common)
        callCheckTimer = t
    }

    private func checkCallEnded() {
        guard breakDeferredForCall else {
            callCheckTimer?.invalidate()
            callCheckTimer = nil
            return
        }
        guard !settings.smartPauseOnCall || !SmartAwareness.isCallActive() else { return }
        clearCallDeferral(resumeDeferredBreak: true)
        if engine.kind.isBreak {
            playSound()
            overlayDismissed = false
            onEvent?(.breakDue)
        }
        refresh()
    }

    private func clearCallDeferral(resumeDeferredBreak: Bool) {
        callCheckTimer?.invalidate()
        callCheckTimer = nil
        let wasDeferred = breakDeferredForCall
        breakDeferredForCall = false
        if wasDeferred, resumeDeferredBreak, engine.kind.isBreak, engine.isPaused {
            engine.resume(at: Date())
        }
    }

    private func refresh() {
        now = Date()
        let state = overlayState
        let visible = overlayVisible
        if state != lastOverlay || visible != lastOverlayVisible {
            // a new break state always shows the full screen again
            if state != lastOverlay, state != .hidden { overlayDismissed = false }
            lastOverlay = state
            lastOverlayVisible = overlayVisible
            onOverlayChange?()
            onHudChange?()
        }
        AmbientSoundEngine.shared.sync(model: self)
        objectWillChange.send()
        retime()
    }

    private func settingsChanged(_ old: EkagraSettings) {
        let s = settings.clamped()
        if s != settings { settings = s; return }
        guard s != old else { return }
        engine.apply(s)
        LookStore.shared.update(from: s)
        if s.shortcuts != old.shortcuts { onShortcutsChange?() }
        if s.notchPillEnabled != old.notchPillEnabled
            || s.ghostHudEnabled != old.ghostHudEnabled
            || s.ghostHudClickThrough != old.ghostHudClickThrough {
            onHudChange?()
        }
        if s.soundscape != old.soundscape && s.soundscape != .off {
            soundscapeMuted = false
        }
        if s.soundscapeVolume != old.soundscapeVolume {
            AmbientSoundEngine.shared.updateVolume(s.soundscapeVolume)
        }
        if s.calendarLoggingEnabled && !old.calendarLoggingEnabled {
            integrations.requestCalendarAccessIfNeeded()
        }
        if !s.smartPauseOnCall && breakDeferredForCall {
            clearCallDeferral(resumeDeferredBreak: true)
            overlayDismissed = false
            onOverlayChange?()
        }
        if s.idlePauseMinutes == 0 && pausedForIdle { pausedForIdle = false }
        if let data = try? Self.settingsEncoder.encode(s) { UserDefaults.standard.set(data, forKey: Self.settingsKey) }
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
        let now = Date()
        let entries = store.entries(since: Calendar.current.date(byAdding: .day, value: -15, to: now) ?? now)
        let twoWeeks = HistoryMath.lastDays(14, entries: entries, now: now)
        week = Array(twoWeeks.suffix(7))
        previousWeekMinutes = twoWeeks.prefix(7).reduce(0) { $0 + $1.minutes }
        today = week.last ?? DayStat(day: now, focusCount: 0, minutes: 0)
        if isHistoryOpen { reloadDetailedHistory() }
    }

    /// Loads full Today / Week / Month / All-time analytics for the History window on demand.
    func reloadDetailedHistory() {
        let now = Date()
        let all = store.allEntries()
        let sixtyDays = HistoryMath.lastDays(60, entries: all, now: now)
        monthDays = Array(sixtyDays.suffix(30))
        previousMonthMinutes = sixtyDays.prefix(30).reduce(0) { $0 + $1.minutes }
        let twoWeeks = Array(sixtyDays.suffix(14))
        week = Array(twoWeeks.suffix(7))
        previousWeekMinutes = twoWeeks.prefix(7).reduce(0) { $0 + $1.minutes }
        today = week.last ?? DayStat(day: now, focusCount: 0, minutes: 0)
        todayHours = HistoryMath.hourly(entries: all, now: now)
        todaySessions = HistoryMath.todaySessions(entries: all, now: now)
        sixMonths = HistoryMath.lastMonths(6, entries: all, now: now)
        streaks = HistoryMath.streaks(entries: all, now: now)
        allTime = HistoryMath.allTimeSummary(entries: all)
    }

    private func playSound() {
        guard settings.playSound else { return }
        SoundPlayer.play(name: settings.soundName, volume: settings.soundVolume)
    }
}
