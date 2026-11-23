import AppKit
import Charts
import Combine
import EkagraCore
import SwiftUI

/// Settings and History. Most themes draw each window as one card over the desktop;
/// Apple Glass uses standard macOS windows: a toolbar-tab Settings window and a Swift Charts history.
@MainActor
final class WindowManager {
    private let model: AppModel
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?
    /// Whether the windows that exist were built for Apple Glass.
    private var builtNative = false
    private var bag = Set<AnyCancellable>()
    private var paneObserver: NSKeyValueObservation?

    init(model: AppModel) {
        self.model = model
        builtNative = LookStore.shared.theme.nativeWindows
        // @Published fires before the value changes, so read the new state on the next turn of the run loop.
        LookStore.shared.objectWillChange
            .sink { [weak self] in DispatchQueue.main.async { self?.lookChanged() } }
            .store(in: &bag)
    }

    func showSettings() {
        settingsWindow = settingsWindow ?? (builtNative ? makeNativeSettings() : makeCustom(title: "Ekagra Settings",
                                                                                            view: SettingsView(model: model),
                                                                                            size: NSSize(width: 600, height: 820),
                                                                                            minimizable: false))
        present(settingsWindow!)
    }

    func showHistory() {
        model.reloadHistory()
        historyWindow = historyWindow ?? (builtNative ? makeNativeHistory() : makeCustom(title: "History",
                                                                                         view: HistoryView(model: model),
                                                                                         size: NSSize(width: 600, height: 650)))
        present(historyWindow!)
    }

    func closeAll() { settingsWindow?.close(); historyWindow?.close() }

    /// Switching to or from Apple Glass rebuilds the windows; open ones reopen in the new style.
    private func lookChanged() {
        let native = LookStore.shared.theme.nativeWindows
        guard native != builtNative else { applyAppearance(); return }
        let reopenSettings = settingsWindow?.isVisible == true
        let reopenHistory = historyWindow?.isVisible == true
        let frame = settingsWindow?.frame
        settingsWindow?.close(); historyWindow?.close()
        settingsWindow = nil; historyWindow = nil
        builtNative = native
        if reopenSettings {
            showSettings()
            if let frame { settingsWindow?.setFrameTopLeftPoint(NSPoint(x: frame.minX, y: frame.maxY)) }
        }
        if reopenHistory { showHistory() }
    }

    /// Standard window chrome follows the theme's light or dark choice, not only the system's.
    private func applyAppearance() {
        let a = NSAppearance(named: LookStore.shared.isDark ? .darkAqua : .aqua)
        settingsWindow?.appearance = a
        historyWindow?.appearance = a
    }

    /// `minimizable` is false for Settings: Apple's HIG dims a settings window's minimize and zoom buttons.
    private func makeCustom<V: View>(title: String, view: V, size: NSSize, minimizable: Bool = true) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: minimizable ? [.titled, .closable, .miniaturizable, .fullSizeContentView] : [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = title
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: ThemeRoot { view })
        w.center()
        return w
    }

    private func makeNativeSettings() -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(tab("General", "gearshape", NativeGeneralSettings(model: model)))
        tabs.addTabViewItem(tab("Look", "paintpalette", NativeLookSettings(model: model)))
        tabs.addTabViewItem(tab("Shortcuts", "keyboard", NativeShortcutSettings(model: model)))
        tabs.addTabViewItem(tab("Sync", "arrow.triangle.2.circlepath", NativeSyncSettings(model: model, sync: model.sync)))
        // Reopen on the pane used last (HIG Settings).
        let paneKey = "ekagra.settings.lastPane"
        tabs.selectedTabViewItemIndex = min(max(UserDefaults.standard.integer(forKey: paneKey), 0), tabs.tabViewItems.count - 1)
        paneObserver = tabs.observe(\.selectedTabViewItemIndex, options: [.new]) { _, change in
            if let i = change.newValue, i >= 0 { UserDefaults.standard.set(i, forKey: paneKey) }
        }
        let w = NSWindow(contentViewController: tabs)
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    private func tab<V: View>(_ label: String, _ symbol: String, _ view: V) -> NSTabViewItem {
        let vc = NSHostingController(rootView: ThemeRoot { view })
        vc.sizingOptions = .preferredContentSize
        vc.title = label
        let item = NSTabViewItem(viewController: vc)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }

    private func makeNativeHistory() -> NSWindow {
        let vc = NSHostingController(rootView: ThemeRoot { NativeHistoryView(model: self.model) })
        vc.sizingOptions = .preferredContentSize
        let w = NSWindow(contentViewController: vc)
        w.title = "History"
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    private func present(_ w: NSWindow) {
        applyAppearance()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        releaseOnClose(w)
    }

    /// A closed window is dropped, not kept hidden: its views stop following the model and its memory
    /// is freed. Reopening builds it again, which takes a few milliseconds.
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
                    if let h = self.historyWindow, ObjectIdentifier(h) == id, !h.isVisible { self.historyWindow = nil }
                }
            }
        }
    }
    private var closeObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
}

extension ThemeID {
    /// Apple Glass uses standard macOS windows and the system menu.
    var nativeWindows: Bool { self == .appleGlass }
}

// MARK: - Custom (themed) Settings

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var hotKeys = HotKeys.shared
    @ObservedObject private var login = LoginItem.shared
    @Environment(\.theme) private var t

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Pill(text: "Settings").frame(maxWidth: .infinity)

                GroupHeading(text: "Look")
                Well {
                    WellRow(divider: false) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Theme")
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                ForEach(ThemeID.allCases, id: \.self) { id in
                                    ThemeSwatch(id: id, selected: model.settings.theme == id) { model.settings.theme = id }
                                }
                            }
                        }
                    }
                    WellRow {
                        HStack {
                            Text("Appearance")
                            Spacer()
                            if model.settings.theme.pinnedDark {
                                Text("Always dark").foregroundStyle(t.muted)
                            } else {
                                ChipPicker(selection: $model.settings.appearance,
                                           options: [(AppearanceChoice.system, "Follow system"), (.light, "Light"), (.dark, "Dark")])
                            }
                        }
                    }
                    WellRow {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Timer style")
                                Spacer()
                                Text(model.settings.effectiveTimer.title).foregroundStyle(t.muted)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                                chip("Theme default", selected: model.settings.timerStyle == nil) { model.settings.timerStyle = nil }
                                ForEach(TimerStyle.allCases, id: \.self) { s in
                                    chip(s.title, selected: model.settings.timerStyle == s) { model.settings.timerStyle = s }
                                }
                            }
                        }
                    }
                }

                GroupHeading(text: "Intervals")
                Well {
                    stepRow("Focus", $model.settings.focusMinutes, 5...60, 5, "min", first: true)
                    stepRow("Short break", $model.settings.shortBreakMinutes, 1...15, 1, "min")
                    stepRow("Long break", $model.settings.longBreakMinutes, 5...40, 5, "min")
                    stepRow("Long break after", $model.settings.roundsBeforeLongBreak, 2...8, 1, "focus")
                }
                note("Changes apply to the next interval, not the one that's running.")

                GroupHeading(text: "Breaks")
                Well {
                    WellRow(divider: false) {
                        HStack {
                            Text("Break alert")
                            Spacer()
                            ChipPicker(selection: $model.settings.breakAlert,
                                       options: [(BreakAlert.fullScreen, "Full screen"), (.notification, "Notification")])
                        }
                    }
                    toggleRow("Heads-up 10 seconds before", "A small card that closes itself after 3 seconds.", $model.settings.headsUp)
                    toggleRow("Start breaks automatically",
                              model.settings.breakAlert == .fullScreen ? "When off, the full screen waits for Start Break." : "When off, the break waits until you start it.",
                              $model.settings.autoStartBreaks)
                    toggleRow("Start focus automatically", "After a 5-second countdown you can cancel.", $model.settings.autoStartFocus)
                    toggleRow("Play a sound", nil, $model.settings.playSound)
                    if model.settings.playSound {
                        WellRow {
                            HStack {
                                Text("Sound")
                                Spacer()
                                SoundPicker(selection: $model.settings.soundName)
                            }
                        }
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
                }

                GroupHeading(text: "Keyboard shortcuts")
                Well {
                    ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.offset) { i, action in
                        WellRow(divider: i > 0) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(action.title)
                                    if hotKeys.taken.contains(action) {
                                        Text("Another app already uses this shortcut").font(.system(size: 12)).foregroundStyle(t.focus)
                                    }
                                }
                                Spacer(minLength: 12)
                                ShortcutRecorder(combo: model.shortcutBinding(action), label: action.title)
                            }
                        }
                    }
                }
                note("These work in any app. While recording, Esc cancels and Delete removes the shortcut.")

                GroupHeading(text: "Sync and backup")
                ThemedSyncRows(model: model, sync: model.sync)
                note(SyncController.footnote)
            }
            .font(.system(size: 14))
            .foregroundStyle(t.fg)
            .padding(.horizontal, 26).padding(.top, 40).padding(.bottom, 22)
        }
        .scrollIndicators(.hidden)
        .onAppear { login.refresh() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 24, glowY: 0.3, shadow: false)
        .ignoresSafeArea()
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .foregroundStyle(selected ? t.selectedFg : t.fg)
                .background(selected ? t.row : t.glass, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? t.controlColor : t.rim2, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stepRow(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, _ step: Int, _ unit: String, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            HStack {
                Text(title)
                Spacer(minLength: 12)
                DotStepper(value: value, range: range, step: step, unit: unit).accessibilityLabel(title)
            }
        }
    }

    private func toggleRow(_ title: String, _ hint: String?, _ isOn: Binding<Bool>, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let hint { Text(hint).font(.system(size: 12)).foregroundStyle(t.muted) }
                }
            }
            .toggleStyle(ThemeSwitch())
        }
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(t.muted).padding(.horizontal, 8)
    }
}

/// A theme in the picker: a chip of its surface with its focus and break colours, and its name.
struct ThemeSwatch: View {
    var id: ThemeID
    var selected: Bool
    var action: () -> Void
    @Environment(\.theme) private var t

    var body: some View {
        let s = Theme.make(id, dark: t.dark, timer: nil)
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Self.ground(s))
                    HStack(spacing: 3) {
                        Circle().fill(s.focus).frame(width: 7, height: 7)
                        Circle().fill(s.brk).frame(width: 7, height: 7)
                    }
                }
                .frame(width: 30, height: 22)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(s.rim2, lineWidth: 1))
                Text(id.title).font(.system(size: 12, weight: selected ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(6)
            .foregroundStyle(t.fg)
            .background(selected ? t.row.opacity(t.rowFg == nil ? 1 : 0.15) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? t.controlColor : t.rim2, lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func ground(_ s: Theme) -> Color {
        switch s.surface {
        case .glass(let tint, _, _): return tint
        case .solid(let colors): return colors.first ?? .black
        case .system: return s.dark ? Color(hex: 0x3A3A3E) : Color(hex: 0xE9E9EC)
        }
    }
}

/// The alert sound, played when chosen.
struct SoundPicker: View {
    @Binding var selection: String
    var body: some View {
        Picker("Sound", selection: $selection) {
            ForEach(["Glass", "Purr", "Tink", "Pop", "Hero", "Submarine", "Ping", "Blow", "Bottle", "Morse"], id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden().pickerStyle(.menu).fixedSize()
        .onChange(of: selection) { _, n in NSSound(named: NSSound.Name(n))?.play() }
    }
}

// MARK: - Custom (themed) History

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @Environment(\.theme) private var t

    private var stats: WeekStats { WeekStats(model: model) }

    var body: some View {
        let s = stats
        VStack(spacing: 14) {
            if let trend = s.trend {
                Pill(text: "\(abs(trend))% vs last week", trend: trend)
            } else {
                Pill(text: model.sync.shortStatus(model.settings.syncMethod, iCloud: model.store.status))
            }
            Text("Last 7 days").font(.system(size: 15)).foregroundStyle(t.muted)
            Num.duration(minutes: s.totalMinutes, dim: t.dim)
                .font(t.num(64)).tracking(64 * t.numeralTracking).monospacedDigit().foregroundStyle(t.fg).themeNumerals(t.focus)

            WeekChart(days: model.week).frame(height: 160)
            HStack(spacing: 0) {
                ForEach(Array(model.week.enumerated()), id: \.offset) { i, d in
                    let today = i == model.week.count - 1
                    Text(today ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.system(size: 11, weight: today ? .semibold : .regular))
                        .foregroundStyle(today ? t.fg : t.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 6) {
                FrostTile {
                    TileText(key: "Focus intervals", value: Text("\(s.totalCount)"), note: "skipped ones don't count")
                }
                FrostTile(flip: true) {
                    TileText(key: "Best day", value: Num.duration(minutes: s.best?.minutes ?? 0, dim: t.dim), note: s.bestNote)
                }
            }
            Text(t.chart == .dots ? "Each dot is 10 minutes of focus. A paused interval counts the time that ran."
                                  : "A paused interval counts the time that ran.")
                .font(.system(size: 12)).foregroundStyle(t.muted)
        }
        .padding(.horizontal, 26).padding(.top, 40).padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 24, glowY: 0.5, shadow: false)
        .ignoresSafeArea()
    }
}

/// Totals for the last seven days, shared by both History windows.
@MainActor
struct WeekStats {
    var totalMinutes: Int
    var totalCount: Int
    var best: DayStat?
    var trend: Int?

    init(model: AppModel) {
        totalMinutes = model.week.reduce(0) { $0 + $1.minutes }
        totalCount = model.week.reduce(0) { $0 + $1.focusCount }
        best = model.week.max { $0.minutes < $1.minutes }
        trend = model.previousWeekMinutes > 0
            ? Int(((Double(totalMinutes) / Double(model.previousWeekMinutes)) - 1) * 100) : nil
    }

    var bestNote: String {
        guard let best, best.minutes > 0 else { return "no focus yet" }
        return best.day.formatted(.dateTime.weekday(.wide))
    }
}

// MARK: - Apple Glass: standard Settings tabs

struct NativeGeneralSettings: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var login = LoginItem.shared
    var body: some View {
        Form {
            Section("Intervals") {
                Stepper("Focus: \(model.settings.focusMinutes) min", value: $model.settings.focusMinutes, in: 5...60, step: 5)
                Stepper("Short break: \(model.settings.shortBreakMinutes) min", value: $model.settings.shortBreakMinutes, in: 1...15)
                Stepper("Long break: \(model.settings.longBreakMinutes) min", value: $model.settings.longBreakMinutes, in: 5...40, step: 5)
                Stepper("Long break after \(model.settings.roundsBeforeLongBreak) focus intervals", value: $model.settings.roundsBeforeLongBreak, in: 2...8)
            }
            Section {
                Picker("Break alert", selection: $model.settings.breakAlert) {
                    Text("Full screen").tag(BreakAlert.fullScreen)
                    Text("Notification").tag(BreakAlert.notification)
                }
                Toggle("Heads-up 10 seconds before", isOn: $model.settings.headsUp)
                Toggle("Start breaks automatically", isOn: $model.settings.autoStartBreaks)
                Toggle("Start focus automatically", isOn: $model.settings.autoStartFocus)
                Toggle("Play a sound", isOn: $model.settings.playSound)
                if model.settings.playSound {
                    LabeledContent("Sound") { SoundPicker(selection: $model.settings.soundName) }
                }
            } header: {
                Text("Breaks")
            } footer: {
                Text("Changes apply to the next interval, not the one that's running.").foregroundStyle(.secondary)
            }
            Section("Menu bar") {
                Picker("Show", selection: $model.settings.menuBarDisplay) {
                    Text("Icon and time").tag(MenuBarDisplay.glyphAndTime)
                    Text("Icon").tag(MenuBarDisplay.glyphOnly)
                    Text("Time").tag(MenuBarDisplay.timeOnly)
                }
                Toggle("Open at login", isOn: login.binding)
                if login.needsApproval {
                    LabeledContent("Needs your approval in Login Items") {
                        Button("Open Login Items…") { login.openSystemSettings() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 600)
        .onAppear { login.refresh() }
    }
}

struct NativeLookSettings: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: $model.settings.theme) {
                    ForEach(ThemeID.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Appearance", selection: $model.settings.appearance) {
                    Text("System").tag(AppearanceChoice.system)
                    Text("Light").tag(AppearanceChoice.light)
                    Text("Dark").tag(AppearanceChoice.dark)
                }
                .pickerStyle(.segmented)
                Picker("Timer style", selection: $model.settings.timerStyle) {
                    Text("Theme default (\(model.settings.theme.defaultTimer.title))").tag(TimerStyle?.none)
                    Divider()
                    ForEach(TimerStyle.allCases, id: \.self) { Text($0.title).tag(TimerStyle?.some($0)) }
                }
            } footer: {
                Text("Apple Glass uses the Mac's own glass, your accent colour and standard controls. Other themes draw their own windows.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 260)
    }
}

struct NativeShortcutSettings: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var hotKeys = HotKeys.shared
    var body: some View {
        Form {
            Section {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    LabeledContent {
                        ShortcutRecorder(combo: model.shortcutBinding(action), label: action.title)
                    } label: {
                        Text(action.title)
                        if hotKeys.taken.contains(action) { Text("Another app already uses this shortcut").foregroundStyle(.red) }
                    }
                }
            } footer: {
                Text("These work in any app. Click a shortcut, then press the new keys. Esc cancels; Delete removes it.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 280)
    }
}

struct NativeSyncSettings: View {
    @ObservedObject var model: AppModel
    @ObservedObject var sync: SyncController
    private var folder: Bool { model.settings.syncMethod == .folder }

    var body: some View {
        Form {
            Section {
                Picker("Sync", selection: $model.settings.syncMethod) {
                    ForEach(SyncController.methods, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if folder {
                    LabeledContent("Folder") {
                        HStack {
                            Text(sync.folderDisplay).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                            Button("Choose…") { sync.chooseFolder() }
                        }
                    }
                }
                LabeledContent("Status") {
                    HStack {
                        Text(sync.statusText(model.settings.syncMethod, iCloud: model.store.status)).foregroundStyle(.secondary)
                        if folder { Button("Sync Now") { sync.syncNow() } }
                    }
                }
            } footer: {
                Text(SyncController.footnote).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Settings and history") {
                    HStack {
                        Button("Export…") { sync.exportBackup() }
                        Button("Import…") { sync.importBackup() }
                    }
                }
            } header: {
                Text("Backup")
            } footer: {
                Text(sync.backupNote ?? "One file you can keep anywhere. Importing adds the records this Mac doesn't have yet.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 380)
    }
}

/// Sync and backup rows for the themed Settings card.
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
                        Button("Sync Now") { sync.syncNow() }.buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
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

// MARK: - Apple Glass: standard History

struct NativeHistoryView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let s = WeekStats(model: model)
        let last = model.week.count - 1
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last 7 days").foregroundStyle(.secondary)
                    Text(HistoryMath.duration(minutes: s.totalMinutes)).font(.system(size: 28, weight: .semibold)).monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(s.totalCount) focus intervals")
                    if let trend = s.trend {
                        Text(trend >= 0 ? "\(trend)% more than last week" : "\(-trend)% less than last week")
                    }
                }
                .foregroundStyle(.secondary)
            }
            Chart {
                ForEach(Array(model.week.enumerated()), id: \.offset) { i, d in
                    BarMark(x: .value("Day", i == last ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated))),
                            y: .value("Minutes", d.minutes))
                        .foregroundStyle(i == last ? Color(nsColor: .systemOrange) : Color.secondary.opacity(0.45))
                        .cornerRadius(5)
                }
            }
            .chartYAxis { AxisMarks(position: .trailing) }
            .frame(height: 220)
            GroupBox {
                LabeledContent("Best day", value: s.best.map { "\(s.bestNote), \(HistoryMath.duration(minutes: $0.minutes))" } ?? "No focus yet")
            }
            Text("Minutes of focus per day. A paused interval counts the time that ran.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 520)
    }
}
