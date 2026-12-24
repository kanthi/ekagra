import AppKit
import Combine
import EkagraCore
import SwiftUI

/// Settings and History. Every theme — including Apple Glass — uses the same unified card layout
/// so switching themes restyles live in place without closing or changing windows.
@MainActor
final class WindowManager {
    private let model: AppModel
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?
    private var bag = Set<AnyCancellable>()

    init(model: AppModel) {
        self.model = model
        // @Published fires before the value changes, so read the new state on the next turn of the run loop.
        LookStore.shared.objectWillChange
            .sink { [weak self] in DispatchQueue.main.async { self?.applyAppearance() } }
            .store(in: &bag)
    }

    func showSettings() {
        settingsWindow = settingsWindow ?? makeCustom(title: "Settings",
                                                      view: SettingsView(model: model),
                                                      size: NSSize(width: 488, height: 650),
                                                      minSize: NSSize(width: 460, height: 480),
                                                      maxSize: NSSize(width: 560, height: 960),
                                                      minimizable: false,
                                                      resizable: true,
                                                      autosaveName: "EkagraSettingsWindowV2")
        present(settingsWindow!)
    }

    func showHistory() {
        model.isHistoryOpen = true
        model.reloadDetailedHistory()
        historyWindow = historyWindow ?? makeCustom(title: "History",
                                                    view: HistoryView(model: model),
                                                    size: NSSize(width: 430, height: 590),
                                                    minSize: NSSize(width: 400, height: 530),
                                                    maxSize: NSSize(width: 520, height: 860),
                                                    minimizable: true,
                                                    resizable: true,
                                                    autosaveName: "EkagraHistoryWindowV3")
        present(historyWindow!)
    }

    func closeAll() { settingsWindow?.close(); historyWindow?.close() }

    /// Standard window chrome follows the theme's light or dark choice, not only the system's.
    private func applyAppearance() {
        let a = NSAppearance(named: LookStore.shared.isDark ? .darkAqua : .aqua)
        settingsWindow?.appearance = a
        historyWindow?.appearance = a
    }

    /// Standard macOS unified-toolbar window: gives the Close / Minimize / Zoom traffic lights Apple's
    /// official concentric inset (~20 pt, centered in a 52 pt titlebar) while keeping the titlebar
    /// transparent so the themed glass card extends seamlessly edge-to-edge.
    /// Per macOS HIG: Settings dims Minimize & Zoom; History dims Zoom (fixed-aspect card).
    private func makeCustom<V: View>(title: String, view: V, size: NSSize,
                                     minSize: NSSize? = nil, maxSize: NSSize? = nil,
                                     minimizable: Bool = true, resizable: Bool = false,
                                     autosaveName: String) -> NSWindow {
        var mask: NSWindow.StyleMask = [.titled, .closable, .fullSizeContentView]
        if minimizable { mask.insert(.miniaturizable) }
        if resizable { mask.insert(.resizable) }

        let initialSize: NSSize
        if let vf = NSScreen.main?.visibleFrame {
            initialSize = NSSize(width: min(size.width, vf.width - 40), height: min(size.height, vf.height - 60))
        } else {
            initialSize = size
        }

        let w = NSWindow(contentRect: NSRect(origin: .zero, size: initialSize),
                         styleMask: mask, backing: .buffered, defer: false)
        w.title = title
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.titlebarSeparatorStyle = .none
        let tb = NSToolbar(identifier: "com.king.ekagra.toolbar.\(autosaveName)")
        tb.delegate = UnifiedToolbarDelegate.shared
        w.toolbar = tb
        w.toolbarStyle = .unified
        w.isMovableByWindowBackground = true
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenNone]
        if let minSize { w.minSize = minSize }
        if let maxSize { w.maxSize = maxSize }
        if !minimizable { w.standardWindowButton(.miniaturizeButton)?.isEnabled = false }
        w.standardWindowButton(.zoomButton)?.isEnabled = false
        w.contentView = NSHostingView(rootView: ThemeRoot { view })
        if !w.setFrameUsingName(autosaveName) { w.center() }
        w.setFrameAutosaveName(autosaveName)
        w.invalidateShadow()
        return w
    }

    private func present(_ w: NSWindow) {
        applyAppearance()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            model.settings.dockIcon.apply()
        }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        releaseOnClose(w)
    }

    /// A closed window is dropped, not kept hidden: its views stop following the model and its memory
    /// is freed. Reopening builds it again, which takes a few milliseconds. Once both Settings and
    /// History are closed, hide the Dock icon again while Ekagra keeps running in the menu bar.
    private func releaseOnClose(_ w: NSWindow) {
        let id = ObjectIdentifier(w)
        guard closeObservers[id] == nil else { return }
        closeObservers[id] = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let o = self.closeObservers.removeValue(forKey: id) { NotificationCenter.default.removeObserver(o) }
                // let the close finish before the last reference goes
                DispatchQueue.main.async {
                    if let s = self.settingsWindow, ObjectIdentifier(s) == id, !s.isVisible { self.settingsWindow = nil }
                    if let h = self.historyWindow, ObjectIdentifier(h) == id, !h.isVisible {
                        self.historyWindow = nil
                        self.model.isHistoryOpen = false
                    }
                    if self.settingsWindow?.isVisible != true, self.historyWindow?.isVisible != true,
                       NSApp.activationPolicy() != .accessory {
                        NSApp.setActivationPolicy(.accessory)
                    }
                }
            }
        }
    }
    private var closeObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
}

/// Provides a single `.flexibleSpace` item so AppKit renders the full 52 pt unified titlebar
/// with Apple's official concentric traffic-light inset (~20 pt from the top-left corner).
@MainActor
private final class UnifiedToolbarDelegate: NSObject, NSToolbarDelegate {
    static let shared = UnifiedToolbarDelegate()
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.flexibleSpace] }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.flexibleSpace] }
}

// MARK: - Settings

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var hotKeys = HotKeys.shared
    @ObservedObject private var login = LoginItem.shared
    @Environment(\.theme) private var t
    @State private var confirmReset = false
    @State private var footerHovered = false

    var body: some View {
        VStack(spacing: 0) {
            // Fixed 52 pt titlebar header: aligns vertically with macOS unified traffic lights
            // so scrolled content never collides with the Close / Minimize / Zoom controls.
            WindowTitleHeader(title: "Settings")
            Rectangle().fill(t.divider).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    SettingsCadenceHeader(
                        focusMinutes: model.settings.focusMinutes,
                        shortBreakMinutes: model.settings.shortBreakMinutes,
                        roundsBeforeLongBreak: model.settings.roundsBeforeLongBreak
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 4)

                    GroupHeading(text: "Appearance")
                    Well {
                        WellRow(divider: false) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Color mode")
                                    Text("Single Aura theme · Halo Circle")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(t.muted)
                                }
                                Spacer(minLength: 10)
                                ChipPicker(
                                    selection: $model.settings.appearance,
                                    options: [(AppearanceChoice.system, "System"), (.light, "Light"), (.dark, "Dark")]
                                )
                            }
                        }
                        WellRow {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Timer font")
                                    Text("Applied across timer, break, and history.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(t.muted)
                                }
                                Spacer(minLength: 8)
                                Picker("Timer font", selection: $model.settings.timerFont) {
                                    ForEach(TimerFont.allCases, id: \.self) { f in
                                        Text(f.title).tag(f)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .fixedSize()
                            }
                        }
                        WellRow {
                            DockIconPicker(selection: $model.settings.dockIcon)
                        }
                    }

                    GroupHeading(text: "Intervals")
                    Well {
                        stepRow("Focus", $model.settings.focusMinutes, 5...60, 5, "min", accent: t.focus, first: true)
                        stepRow("Short break", $model.settings.shortBreakMinutes, 1...15, 1, "min", accent: t.brk)
                        stepRow("Long break", $model.settings.longBreakMinutes, 5...40, 5, "min", accent: t.brk)
                        stepRow("Long break after", $model.settings.roundsBeforeLongBreak, 2...8, 1, "focus", accent: t.focus)
                    }
                    note("Changes apply to the next interval, not the one that's running.")

                    GroupHeading(text: "Breaks", mint: true)
                    Well {
                        WellRow(divider: false) {
                            HStack {
                                Text("Break alert")
                                Spacer()
                                ChipPicker(selection: $model.settings.breakAlert,
                                           options: [(BreakAlert.fullScreen, "Full screen"), (.notification, "Notification")])
                            }
                        }
                        toggleRow("Heads-up 10 seconds before", "Closes automatically 2 seconds before the break starts.", $model.settings.headsUp, accent: t.brk)
                        toggleRow("Start breaks automatically",
                                  model.settings.breakAlert == .fullScreen ? "When off, the full screen waits for Start Break." : "When off, the break waits until you start it.",
                                  $model.settings.autoStartBreaks, accent: t.brk)
                        toggleRow("Start focus automatically", "After a 5-second countdown you can cancel.", $model.settings.autoStartFocus, accent: t.focus)
                        toggleRow("Overtime (Flowtime)", "Count up past 00:00 so focus ends when you're ready.", $model.settings.overtimeMode, accent: t.focus)
                        toggleRow("Pause breaks during calls", "Wait until your microphone or camera turns off.", $model.settings.smartPauseOnCall, accent: t.brk)
                        WellRow {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Auto-pause when idle")
                                    Text("Pause focus after inactivity.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(t.muted)
                                }
                                Spacer(minLength: 10)
                                ChipPicker(
                                    selection: $model.settings.idlePauseMinutes,
                                    options: [(0, "Off"), (5, "5 min"), (10, "10 min")]
                                )
                            }
                        }
                        toggleRow("Play a sound", nil, $model.settings.playSound, accent: t.brk)
                        if model.settings.playSound {
                            WellRow {
                                HStack {
                                    Text("Sound")
                                    Spacer()
                                    SoundPicker(selection: $model.settings.soundName, volume: model.settings.soundVolume)
                                }
                            }
                            stepRow("Volume", volumePercentBinding, 10...100, 10, "%", accent: t.brk)
                        }
                    }

                    GroupHeading(text: "Menu bar")
                    Well {
                        WellRow(divider: false) {
                            HStack {
                                Text("Show")
                                Spacer()
                                ChipPicker(selection: $model.settings.menuBarDisplay,
                                           options: [(MenuBarDisplay.glyphAndTime, "Icon and time"), (.glyphOnly, "Icon"), (.timeOnly, "Time")])
                            }
                        }
                        toggleRow("Open at login",
                                  login.needsApproval ? "Allow Ekagra in System Settings → General → Login Items." : "You can also turn this off in System Settings → Login Items.",
                                  login.binding)
                        if login.needsApproval {
                            WellRow {
                                HStack {
                                    Text("Needs your approval in Login Items").font(.system(size: 11.5)).foregroundStyle(t.muted)
                                    Spacer()
                                    Button("Open Login Items…") { login.openSystemSettings() }
                                        .buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                                }
                            }
                        }
                    }

                    GroupHeading(text: "Floating timer")
                    Well {
                        toggleRow("Show floating timer", "Drag the time to move it across your desktop.",
                                  $model.settings.ghostHudEnabled, accent: t.brk, first: true)
                        if model.settings.ghostHudEnabled {
                            WellRow {
                                HStack {
                                    Text("Size")
                                    Spacer()
                                    ChipPicker(selection: $model.settings.ghostHudCompact,
                                               options: [(false, "Standard"), (true, "Compact")])
                                }
                            }
                            stepRow("Resting opacity", Binding(
                                get: { Int((model.settings.ghostHudOpacity * 100).rounded()) },
                                set: { model.settings.ghostHudOpacity = Double($0) / 100 }
                            ), 15...100, 5, "%", accent: t.brk)
                            toggleRow("Click-through", "Send clicks to the app underneath. Turn off to move the timer.",
                                      $model.settings.ghostHudClickThrough, accent: t.brk)
                        }
                    }

                    GroupHeading(text: "Keyboard shortcuts")
                    Well {
                        ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.offset) { i, action in
                            WellRow(divider: i > 0) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(action.title)
                                        if hotKeys.taken.contains(action) {
                                            Text("Another app already uses this shortcut").font(.system(size: 11.5)).foregroundStyle(t.focus)
                                        }
                                    }
                                    Spacer(minLength: 10)
                                    ShortcutRecorder(combo: model.shortcutBinding(action), label: action.title)
                                }
                            }
                        }
                    }
                    note("These work in any app. While recording, Esc cancels and Delete removes the shortcut.")

                    GroupHeading(text: "Sync and backup", mint: true)
                    ThemedSyncRows(model: model, sync: model.sync)
                    note(SyncController.footnote)

                    VStack(spacing: 8) {
                        Button("Reset Settings to Defaults…") { confirmReset = true }
                            .themedButton(.glass, height: 30, fill: false)

                        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                            let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
                            let text = build.map { "Ekagra \(version) (\($0))" } ?? "Ekagra \(version)"
                            Text(text)
                                .font(.system(size: 10.5))
                                .foregroundStyle(t.fg)
                                .opacity(0.45)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .compositingGroup()
                    .opacity(footerHovered || t.highContrast ? 1.0 : 0.62)
                    .onHover { inside in
                        withAnimation(.easeOut(duration: 0.20)) { footerHovered = inside }
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(t.fg)
                .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 20)
                .background(GlassScrollConfigurator(lightText: t.lightText))
            }
            .noTopScrollEdgeEffect()
            .clipped()
        }
        .onAppear { login.refresh() }
        .confirmationDialog("Reset all settings to defaults?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset Settings", role: .destructive) { model.resetSettings() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Intervals, break behavior, the Dock icon, and shortcuts will return to their defaults. Your focus history and sync folder are kept.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.3, shadow: false, activeBlur: false)
        .ignoresSafeArea()
    }

    private var volumePercentBinding: Binding<Int> {
        Binding(
            get: { Int((model.settings.soundVolume * 100).rounded() / 10) * 10 },
            set: { newPct in
                let clamped = min(max(newPct, 10), 100)
                let next = Double(clamped) / 100.0
                if abs(model.settings.soundVolume - next) > 0.001 {
                    model.settings.soundVolume = next
                    SoundPlayer.play(name: model.settings.soundName, volume: next)
                }
            }
        )
    }

    private func stepRow(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, _ step: Int, _ unit: String, accent: Color? = nil, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                DotStepper(value: value, range: range, step: step, unit: unit, accent: accent).accessibilityLabel(title)
            }
        }
    }

    private func toggleRow(_ title: String, _ hint: String?, _ isOn: Binding<Bool>, accent: Color? = nil, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let hint { Text(hint).font(.system(size: 11.5)).foregroundStyle(t.muted) }
                }
            }
            .toggleStyle(ThemeSwitch(accent: accent))
        }
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 11)).foregroundStyle(t.muted).padding(.horizontal, 6)
    }
}

/// Live 1A Dot-Matrix cadence hero at the top of Settings: reflects live Focus duration & selected TimerFont.
struct SettingsCadenceHeader: View {
    var focusMinutes: Int
    var shortBreakMinutes: Int
    var roundsBeforeLongBreak: Int
    @Environment(\.theme) private var t

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(t.focus)
                    .frame(width: 6, height: 6)
                    .shadow(color: t.glow > 0 ? t.focus.opacity(0.7) : .clear, radius: 3)
                Text("\(focusMinutes)m focus · \(shortBreakMinutes)m break · long after \(roundsBeforeLongBreak)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .foregroundStyle(t.muted)
            .padding(.horizontal, 11)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38))
            )
            .overlay(
                Capsule().strokeBorder(
                    t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86),
                    lineWidth: t.highContrast ? 1.5 : 1
                )
            )

            ClockText(seconds: TimeInterval(focusMinutes * 60), size: 42, accent: t.focus)
                .padding(.top, 2)
        }
        .padding(.vertical, 2)
    }
}

/// The alert sound, played when chosen at the configured chime volume.
struct SoundPicker: View {
    @Binding var selection: String
    var volume: Double
    private var safeSelection: Binding<String> {
        Binding(
            get: { SoundPlayer.allSounds.contains(selection) ? selection : SoundPlayer.auraChimes[0] },
            set: { selection = $0 }
        )
    }
    var body: some View {
        Picker("Sound", selection: safeSelection) {
            ForEach(SoundPlayer.auraChimes, id: \.self) { Text($0).tag($0) }
            Divider()
            ForEach(SoundPlayer.systemSounds, id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden().pickerStyle(.menu).fixedSize()
        .onChange(of: selection) { _, n in SoundPlayer.play(name: n, volume: volume) }
    }
}

// MARK: - Window titlebar header

/// Fixed 52 pt titlebar header matching macOS's unified toolbar height so the centered title aligns
/// cleanly with the Close / Minimize / Zoom buttons and leaves clear breathing room above content.
struct WindowTitleHeader: View {
    var title: String
    @Environment(\.theme) private var t

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(t.fg.opacity(0.9))
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
    }
}

// MARK: - History

enum HistoryRange: String, CaseIterable {
    case today, week, month, all

    var title: String {
        switch self {
        case .today: return "Today"
        case .week: return "Week"
        case .month: return "Month"
        case .all: return "All"
        }
    }
}

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var sync: SyncController
    @AppStorage("ekagra.history.range") private var rangeRaw = HistoryRange.week.rawValue
    @State private var hoveredHour: Int?
    @State private var hoveredWeekIndex: Int?
    @State private var hoveredMonthDay: DayStat?
    @State private var hoveredSixMonthIndex: Int?
    @State private var footerHovered = false
    @Environment(\.theme) private var t

    init(model: AppModel) {
        self.model = model
        _sync = ObservedObject(wrappedValue: model.sync)
    }

    private var range: HistoryRange { HistoryRange(rawValue: rangeRaw) ?? .week }
    private var rangeBinding: Binding<HistoryRange> {
        Binding(get: { range }, set: { rangeRaw = $0.rawValue })
    }

    private var weekStats: PeriodStats { PeriodStats(days: model.history.week, previousMinutes: model.history.previousWeekMinutes) }
    private var monthStats: PeriodStats { PeriodStats(days: model.history.monthDays, previousMinutes: model.history.previousMonthMinutes) }

    var body: some View {
        VStack(spacing: 0) {
            WindowTitleHeader(title: "History")
            Rectangle().fill(t.divider).frame(height: 1)

            ScrollView {
                VStack(spacing: 14) {
                    ChipPicker(selection: rangeBinding,
                               options: HistoryRange.allCases.map { ($0, $0.title) })

                    switch range {
                    case .today: todaySection
                    case .week: weekSection
                    case .month: monthSection
                    case .all: allTimeSection
                    }

                    Text("\(sync.shortStatus(model.settings.syncMethod, iCloud: model.store.status)) · Skipped intervals don’t count")
                        .font(.system(size: 10.5))
                        .foregroundStyle(t.fg)
                        .opacity(footerHovered ? 0.62 : 0.30)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .onHover { inside in
                            withAnimation(.easeOut(duration: 0.20)) { footerHovered = inside }
                        }
                }
                .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 18)
                .background(GlassScrollConfigurator(lightText: t.lightText))
            }
            .noTopScrollEdgeEffect()
            .clipped()
        }
        .background {
            Group {
                Button("") { rangeRaw = HistoryRange.today.rawValue }.keyboardShortcut("1", modifiers: .command)
                Button("") { rangeRaw = HistoryRange.week.rawValue }.keyboardShortcut("2", modifiers: .command)
                Button("") { rangeRaw = HistoryRange.month.rawValue }.keyboardShortcut("3", modifiers: .command)
                Button("") { rangeRaw = HistoryRange.all.rawValue }.keyboardShortcut("4", modifiers: .command)
            }
            .labelsHidden()
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.42, shadow: false, activeBlur: false)
        .ignoresSafeArea()
    }

    // MARK: Today

    private var todaySection: some View {
        let day = model.history.today
        let sessions = model.history.todaySessions
        let avgSession = day.focusCount > 0 ? day.minutes / day.focusCount : 0
        let currentHour = Calendar.current.component(.hour, from: Date())
        let peak = HistoryMath.peakHour(hours: model.history.todayHours)
        let hourRange = TodayHourlyChart.visibleRange(for: model.history.todayHours, currentHour: currentHour)
        let chartCaption: String = {
            if let h = hoveredHour, h < model.history.todayHours.count {
                let s = model.history.todayHours[h]
                return "\(Self.hourLabel(h)) · \(HistoryMath.duration(minutes: s.minutes)) · \(s.focusCount) focus"
            }
            return "Hourly dot-pulse · 1 dot = \(TodayHourlyChart.stepMinutes) min"
        }()
        let chartRight = peak.map { "Peak · \(Self.hourLabel($0.hour))" } ?? "24 h"
        let peakVal: (String, String, String) = {
            if let peak {
                let isPM = peak.hour >= 12
                let h12 = peak.hour == 0 ? 12 : (peak.hour > 12 ? peak.hour - 12 : peak.hour)
                return ("\(h12)", isPM ? "PM" : "AM", "\(peak.minutes) min focused")
            }
            return ("—", "", "no focus yet")
        }()

        return VStack(spacing: 14) {
            HistoryHeroHeader(
                pillText: day.focusCount == 0 ? "No focus finished yet" : "\(day.focusCount) focus interval\(day.focusCount == 1 ? "" : "s") today",
                trend: nil,
                minutes: day.minutes
            )

            HistoryVizBox(
                caption: chartCaption,
                captionActive: hoveredHour != nil,
                rightText: chartRight,
                rightMint: peak != nil
            ) {
                VStack(spacing: 4) {
                    TodayHourlyChart(hours: model.history.todayHours, currentHour: currentHour, hoveredHour: $hoveredHour)
                        .frame(height: 122)
                    HStack {
                        if hourRange.lowerBound == 0 {
                            Text("12a"); Spacer(); Text("6a"); Spacer(); Text("12p"); Spacer(); Text("6p"); Spacer(); Text("11p")
                        } else {
                            Text("6a"); Spacer(); Text("10a"); Spacer(); Text("2p"); Spacer(); Text("6p"); Spacer(); Text("10p")
                        }
                    }
                    .font(.system(size: 9.5)).foregroundStyle(t.muted).monospacedDigit()
                }
            }

            HistoryStatStrip(items: [
                HistoryStatItem(
                    key: "Intervals",
                    value: "\(day.focusCount)",
                    unit: "",
                    note: avgSession > 0 ? "avg \(avgSession)m each" : "none yet",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Peak",
                    value: peakVal.0,
                    unit: peakVal.1,
                    note: peakVal.2,
                    mint: false
                ),
                HistoryStatItem(
                    key: "Streak",
                    value: "\(model.history.streaks.current)",
                    unit: "d",
                    note: model.history.streaks.best > 0 ? "best \(model.history.streaks.best) days" : "start today",
                    mint: true
                ),
            ])

            if !sessions.isEmpty {
                VStack(spacing: 7) {
                    ForEach(Array(sessions.enumerated()), id: \.offset) { _, entry in
                        let mins = max(1, Int((entry.seconds / 60).rounded()))
                        HStack(spacing: 8) {
                            Circle()
                                .fill(entry.countsAsInterval ? t.focus : t.brk)
                                .frame(width: 5.5, height: 5.5)
                            Text("\(entry.start.formatted(date: .omitted, time: .shortened)) – \(entry.end.formatted(date: .omitted, time: .shortened))")
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(t.fg)
                            if !entry.label.isEmpty {
                                Text(entry.label)
                                    .font(.system(size: 11))
                                    .foregroundStyle(t.muted)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(Self.compactDuration(mins))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(t.muted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86), lineWidth: t.highContrast ? 1.5 : 1)
                )
            }
        }
    }

    // MARK: Week

    private var weekSection: some View {
        let s = weekStats
        let activeDays = model.history.week.filter { $0.minutes > 0 }.count
        let dailyAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let stepMins = WeekChart.stepMinutes(for: model.history.week)
        let chartCaption: String = {
            if let idx = hoveredWeekIndex, idx < model.history.week.count {
                let d = model.history.week[idx]
                let label = idx == model.history.week.count - 1 ? "Today" : d.day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                return "\(label) · \(HistoryMath.duration(minutes: d.minutes)) · \(d.focusCount) focus"
            }
            return "Each dot = \(stepMins) min focus"
        }()
        let chartRight = dailyAvg > 0 ? "avg \(Self.compactDuration(dailyAvg))/d" : "7 days"
        let bestParts = Self.splitDuration(s.best?.minutes ?? 0)

        return VStack(spacing: 14) {
            HistoryHeroHeader(
                pillText: s.trend.map { "\(abs($0))% vs last week" } ?? "Last 7 days",
                trend: s.trend,
                minutes: s.totalMinutes
            )

            HistoryVizBox(
                caption: chartCaption,
                captionActive: hoveredWeekIndex != nil,
                rightText: chartRight,
                rightMint: false
            ) {
                VStack(spacing: 6) {
                    WeekChart(days: model.history.week, hoveredIndex: $hoveredWeekIndex).frame(height: 142)
                    HStack(spacing: 0) {
                        ForEach(Array(model.history.week.enumerated()), id: \.offset) { i, d in
                            let isToday = i == model.history.week.count - 1
                            let isHot = hoveredWeekIndex == i
                            Text(isToday ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.system(size: 10.5, weight: isToday || isHot ? .semibold : .regular))
                                .foregroundStyle(isToday ? (t.dark ? t.brkHi : Color(hex: 0x1F8456)) : (isHot ? t.fg : t.muted))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            HistoryStatStrip(items: [
                HistoryStatItem(
                    key: "Intervals",
                    value: "\(s.totalCount)",
                    unit: "",
                    note: "\(activeDays) of 7 active",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Best day",
                    value: bestParts.0,
                    unit: bestParts.1,
                    note: s.bestWeekdayNote,
                    mint: false
                ),
                HistoryStatItem(
                    key: "Streak",
                    value: "\(model.history.streaks.current)",
                    unit: "d",
                    note: model.history.streaks.best > 0 ? "best \(model.history.streaks.best) days" : "no streak yet",
                    mint: true
                ),
            ])
        }
    }

    // MARK: Month

    private var monthSection: some View {
        let s = monthStats
        let activeDays = model.history.monthDays.filter { $0.minutes > 0 }.count
        let activeAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let intervalAvg = s.totalCount > 0 ? s.totalMinutes / s.totalCount : 0
        let caption: String = {
            if let d = hoveredMonthDay {
                return "\(d.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(HistoryMath.duration(minutes: d.minutes)) · \(d.focusCount) focus"
            }
            return "30-day dot constellation · size = depth"
        }()

        return VStack(spacing: 14) {
            HistoryHeroHeader(
                pillText: s.trend.map { "\(abs($0))% vs prior 30d" } ?? "Last 30 days",
                trend: s.trend,
                minutes: s.totalMinutes
            )

            HistoryVizBox(
                caption: caption,
                captionActive: hoveredMonthDay != nil,
                rightText: "\(activeDays)/30 active",
                rightMint: false
            ) {
                MonthHeatmap(days: model.history.monthDays, hoveredDay: $hoveredMonthDay)
            }

            HistoryStatStrip(items: [
                HistoryStatItem(
                    key: "Active",
                    value: "\(activeDays)",
                    unit: "/30",
                    note: activeAvg > 0 ? "avg \(Self.compactDuration(activeAvg))/d" : "no active days",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Intervals",
                    value: "\(s.totalCount)",
                    unit: "",
                    note: intervalAvg > 0 ? "avg \(intervalAvg)m each" : "none yet",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Streak",
                    value: "\(model.history.streaks.current)",
                    unit: "d",
                    note: model.history.streaks.best > 0 ? "best \(model.history.streaks.best) days" : "no streak yet",
                    mint: true
                ),
            ])
        }
    }

    // MARK: All Time

    private var allTimeSection: some View {
        let a = model.history.allTime
        let sinceText = a.firstDay.map { "Since \($0.formatted(.dateTime.month(.abbreviated).year()))" } ?? "All time"
        let stepMins = SixMonthChart.stepMinutes(for: model.history.sixMonths)
        let stepLabel = stepMins % 60 == 0 ? "\(stepMins / 60) h" : "\(stepMins) min"
        let chartCaption: String = {
            if let idx = hoveredSixMonthIndex, idx < model.history.sixMonths.count {
                let m = model.history.sixMonths[idx]
                return "\(m.month.formatted(.dateTime.month(.wide).year())) · \(HistoryMath.duration(minutes: m.minutes)) · \(m.focusCount) focus · \(m.activeDays)d"
            }
            return "6-month dot matrix · 1 dot = \(stepLabel)"
        }()
        let growing = model.history.sixMonths.count >= 2 && (model.history.sixMonths.last?.minutes ?? 0) > (model.history.sixMonths[model.history.sixMonths.count - 2].minutes)
        let bestParts = Self.splitDuration(a.bestDay?.minutes ?? 0)

        return VStack(spacing: 14) {
            HistoryHeroHeader(pillText: sinceText, trend: nil, minutes: a.totalMinutes)

            HistoryVizBox(
                caption: chartCaption,
                captionActive: hoveredSixMonthIndex != nil,
                rightText: growing ? "Growing ↑" : "6 months",
                rightMint: growing
            ) {
                VStack(spacing: 6) {
                    SixMonthChart(months: model.history.sixMonths, hoveredIndex: $hoveredSixMonthIndex).frame(height: 142)
                    HStack(spacing: 0) {
                        ForEach(Array(model.history.sixMonths.enumerated()), id: \.offset) { i, m in
                            let isCurrent = i == model.history.sixMonths.count - 1
                            let isHot = hoveredSixMonthIndex == i
                            Text(m.month.formatted(.dateTime.month(.abbreviated)))
                                .font(.system(size: 10.5, weight: isCurrent || isHot ? .semibold : .regular))
                                .foregroundStyle(isCurrent ? (t.dark ? t.brkHi : Color(hex: 0x1F8456)) : (isHot ? t.fg : t.muted))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            HistoryStatStrip(items: [
                HistoryStatItem(
                    key: "Sessions",
                    value: "\(a.totalCount)",
                    unit: "",
                    note: a.activeDays > 0 ? "\(a.activeDays) active days" : "no focus yet",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Best ever",
                    value: bestParts.0,
                    unit: bestParts.1,
                    note: a.bestDay.map { $0.day.formatted(.dateTime.month(.abbreviated).day()) } ?? "no focus yet",
                    mint: false
                ),
                HistoryStatItem(
                    key: "Best streak",
                    value: "\(model.history.streaks.best)",
                    unit: "d",
                    note: "current \(model.history.streaks.current)d",
                    mint: true
                ),
            ])
        }
    }

    static func compactDuration(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" : "\(minutes)m"
    }

    static func splitDuration(_ minutes: Int) -> (String, String) {
        if minutes >= 60 {
            return ("\(minutes / 60)h \(String(format: "%02d", minutes % 60))", "m")
        }
        return ("\(minutes)", "m")
    }

    private static func hourLabel(_ h: Int) -> String {
        switch h {
        case 0: return "12 AM"
        case 1..<12: return "\(h) AM"
        case 12: return "12 PM"
        default: return "\(h - 12) PM"
        }
    }
}

// MARK: - Concept 1A Shared Instrument Primitives

struct HistoryHeroHeader: View {
    var pillText: String
    var trend: Int?
    var minutes: Int
    @Environment(\.theme) private var t

    private var isPositiveTrend: Bool { (trend ?? -1) >= 0 && trend != nil }

    var body: some View {
        let brkInk = t.dark ? t.brkHi : Color(hex: 0x1F8456)
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                if let trend {
                    Triangle()
                        .fill(trend >= 0 ? brkInk : t.focus)
                        .frame(width: 8, height: 6)
                        .rotationEffect(.degrees(trend >= 0 ? 0 : 180))
                } else {
                    Circle()
                        .fill(t.focus)
                        .frame(width: 6, height: 6)
                        .shadow(color: t.glow > 0 ? t.focus.opacity(0.7) : .clear, radius: 3)
                }
                Text(pillText)
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .foregroundStyle(isPositiveTrend ? brkInk : t.muted)
            .padding(.horizontal, 11)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(
                    isPositiveTrend
                        ? t.brk.opacity(t.dark ? 0.11 : 0.12)
                        : (t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38))
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isPositiveTrend
                        ? t.brk.opacity(0.42)
                        : (t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86)),
                    lineWidth: t.highContrast ? 1.5 : 1
                )
            )

            DurationHeroText(minutes: minutes, accent: t.focus, height: 33)
                .padding(.top, 2)
        }
        .padding(.vertical, 2)
    }
}

struct HistoryVizBox<Content: View>: View {
    var caption: String
    var captionActive: Bool
    var rightText: String
    var rightMint: Bool
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let brkInk = t.dark ? t.brkHi : Color(hex: 0x1F8456)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(caption)
                    .font(.system(size: 11.5, weight: captionActive ? .semibold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(captionActive ? t.fg : t.muted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(rightText)
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(rightMint ? brkInk : t.dim)
            }
            content
        }
        .padding(.horizontal, 14)
        .padding(.top, 13)
        .padding(.bottom, 12)
        .background {
            if t.highContrast {
                shape.fill(t.bentoBg)
            } else {
                shape.fill(t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38))
            }
        }
        .overlay(
            shape.strokeBorder(
                t.highContrast
                    ? t.fg
                    : (t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86)),
                lineWidth: t.highContrast ? 1.5 : 1
            )
        )
    }
}

struct HistoryStatItem {
    var key: String
    var value: String
    var unit: String
    var note: String
    var mint: Bool
}

/// 3-column whispered crystal glass stat strip matching Mockup 1A (rests softly at 78%, blooms to 100% on hover).
struct HistoryStatStrip: View {
    var items: [HistoryStatItem]
    @State private var stripHovered = false
    @Environment(\.theme) private var t

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                StatCell(item: item)
            }
        }
        .compositingGroup()
        .opacity(stripHovered || t.highContrast ? 1.0 : 0.80)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.22)) { stripHovered = inside }
        }
    }

    private struct StatCell: View {
        var item: HistoryStatItem
        @State private var hovering = false
        @Environment(\.theme) private var t

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(item.mint ? t.brk : t.focus)
                        .frame(width: 4.5, height: 4.5)
                        .opacity(0.88)
                    Text(item.key)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(t.muted)
                        .lineLimit(1)
                }
                HStack(alignment: .lastTextBaseline, spacing: 1) {
                    Text(item.value)
                        .font(.system(size: 16, weight: .semibold))
                        .tracking(-0.35)
                        .monospacedDigit()
                        .foregroundStyle(t.fg)
                    if !item.unit.isEmpty {
                        Text(item.unit)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(t.dim)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text(item.note)
                    .font(.system(size: 10))
                    .foregroundStyle(t.dim)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.top, 10)
            .padding(.bottom, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if t.highContrast {
                    shape.fill(t.bentoBg)
                } else {
                    shape.fill(
                        t.dark
                            ? Color.white.opacity(hovering ? 0.068 : 0.042)
                            : Color.white.opacity(hovering ? 0.56 : 0.38)
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    t.highContrast
                        ? t.fg
                        : (item.mint
                            ? t.brk.opacity(t.dark ? 0.30 : 0.36)
                            : (t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86))),
                    lineWidth: t.highContrast ? 1.5 : 1
                )
            )
            .onHover { inside in
                withAnimation(.easeOut(duration: 0.16)) { hovering = inside }
            }
        }
    }
}

/// Totals for a multi-day period (Week or Month) with trend against the preceding period.
struct PeriodStats {
    var totalMinutes: Int
    var totalCount: Int
    var best: DayStat?
    var trend: Int?

    init(days: [DayStat], previousMinutes: Int) {
        totalMinutes = days.reduce(0) { $0 + $1.minutes }
        totalCount = days.reduce(0) { $0 + $1.focusCount }
        best = days.max { $0.minutes < $1.minutes }
        trend = previousMinutes > 0
            ? Int(((Double(totalMinutes) / Double(previousMinutes)) - 1) * 100) : nil
    }

    var bestWeekdayNote: String {
        guard let best, best.minutes > 0 else { return "no focus yet" }
        return best.day.formatted(.dateTime.weekday(.wide))
    }

    var bestDateNote: String {
        guard let best, best.minutes > 0 else { return "no focus yet" }
        return best.day.formatted(.dateTime.month(.abbreviated).day())
    }
}

// MARK: - Sync and backup rows

/// Sync and backup rows for the Settings card.
struct ThemedSyncRows: View {
    @ObservedObject var model: AppModel
    @ObservedObject var sync: SyncController
    @Environment(\.theme) private var t
    private var folder: Bool { model.settings.syncMethod == .folder }

    var body: some View {
        Well {
            WellRow(divider: false) {
                HStack {
                    Text("Sync")
                    Spacer()
                    ChipPicker(selection: $model.settings.syncMethod, options: SyncController.methods.map { ($0, $0.title) })
                }
            }
            if folder {
                WellRow {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Folder")
                            Text(sync.folderDisplay).font(.system(size: 12)).foregroundStyle(t.muted).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 12)
                        Button("Choose…") { sync.chooseFolder() }.buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                    }
                }
            }
            WellRow {
                HStack {
                    Text("Status")
                    Spacer(minLength: 12)
                    Text(sync.statusText(model.settings.syncMethod, iCloud: model.store.status))
                        .foregroundStyle(t.muted).multilineTextAlignment(.trailing)
                    if folder {
                        Button("Sync Now") { sync.syncNow(forceWrite: true) }.buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                    }
                }
            }
            WellRow {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Backup")
                        Text(sync.backupNote ?? "Settings and history, as one file").font(.system(size: 12)).foregroundStyle(t.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button("Export…") { sync.exportBackup() }.buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                    Button("Import…") { sync.importBackup() }.buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                }
            }
        }
    }
}

// MARK: - Transparent, subtle glassy overlay scrollbar

/// Transparent overlay `NSScroller` with zero background track and a slim translucent frosted-glass
/// capsule thumb that lets the themed glass card and wallpaper show through cleanly.
private final class GlassScroller: NSScroller {
    var lightText = true { didSet { if oldValue != lightText { needsDisplay = true } } }
    private var hovering = false

    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat { 12 }
    override var isOpaque: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
        super.mouseEntered(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
        super.mouseExited(with: event)
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
        // Intentionally empty: keep the track 100% transparent so the glass surface shines through.
    }

    override func draw(_ dirtyRect: NSRect) {
        drawKnob()
    }

    override func drawKnob() {
        guard knobProportion < 0.999 else { return }
        let k = rect(for: .knob)
        guard !k.isEmpty, k.height > 2 else { return }
        let w: CGFloat = hovering ? 7 : 5.5
        let insetY: CGFloat = 4
        let h = max(24, k.height - insetY * 2)
        let pill = NSRect(x: k.maxX - w - 3, y: k.minY + insetY, width: w, height: min(h, k.height))
        let path = NSBezierPath(roundedRect: pill, xRadius: w / 2, yRadius: w / 2)

        let topColor: NSColor
        let bottomColor: NSColor
        let rimColor: NSColor
        if lightText {
            topColor = NSColor.white.withAlphaComponent(hovering ? 0.34 : 0.22)
            bottomColor = NSColor.white.withAlphaComponent(hovering ? 0.20 : 0.12)
            rimColor = NSColor.white.withAlphaComponent(hovering ? 0.42 : 0.28)
        } else {
            topColor = NSColor.white.withAlphaComponent(hovering ? 0.72 : 0.56)
            bottomColor = NSColor(srgbRed: 0.85, green: 0.89, blue: 0.93, alpha: hovering ? 0.54 : 0.38)
            rimColor = NSColor.black.withAlphaComponent(hovering ? 0.22 : 0.14)
        }

        if let grad = NSGradient(starting: topColor, ending: bottomColor) {
            grad.draw(in: path, angle: 90)
        }
        rimColor.setStroke()
        path.lineWidth = 0.75
        path.stroke()
    }
}

/// Configures the enclosing SwiftUI `ScrollView`'s `NSScrollView` to stay transparent, always use
/// overlay scrollers (even when macOS "Show scroll bars: Always" is enabled), and draw `GlassScroller`.
private struct GlassScrollConfigurator: NSViewRepresentable {
    var lightText: Bool

    func makeNSView(context: Context) -> ProbeView {
        let v = ProbeView()
        v.lightText = lightText
        return v
    }

    func updateNSView(_ v: ProbeView, context: Context) {
        v.lightText = lightText
        v.configure()
    }

    final class ProbeView: NSView {
        var lightText = true
        private weak var scrollView: NSScrollView?
        private var styleObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configure()
            DispatchQueue.main.async { [weak self] in self?.configure() }
        }

        deinit {
            if let o = styleObserver { NotificationCenter.default.removeObserver(o) }
        }

        func configure() {
            guard let sv = scrollView ?? enclosingScrollView else { return }
            scrollView = sv
            sv.drawsBackground = false
            sv.contentView.drawsBackground = false
            sv.scrollerStyle = .overlay
            sv.autohidesScrollers = true
            sv.hasVerticalScroller = true
            sv.hasHorizontalScroller = false

            let scroller: GlassScroller
            if let existing = sv.verticalScroller as? GlassScroller {
                scroller = existing
            } else {
                scroller = GlassScroller()
                sv.verticalScroller = scroller
                sv.tile()
                sv.reflectScrolledClipView(sv.contentView)
            }
            scroller.lightText = lightText

            if styleObserver == nil {
                styleObserver = NotificationCenter.default.addObserver(
                    forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                    object: nil, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.configure() }
                }
            }
        }
    }
}

private extension View {
    /// Prevents macOS 26+ scroll edge pocket blur from sitting below our crisp 1 pt header divider.
    @ViewBuilder func noTopScrollEdgeEffect() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}
