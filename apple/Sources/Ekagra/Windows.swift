import AppKit
import Combine
import EkagraCore
import SwiftUI

/// Settings and History. Every theme — including Glass — uses the same unified card layout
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
                                                      size: NSSize(width: 580, height: 720),
                                                      minSize: NSSize(width: 540, height: 480),
                                                      maxSize: NSSize(width: 640, height: 1000),
                                                      minimizable: false,
                                                      resizable: true,
                                                      autosaveName: "EkagraSettingsWindow")
        present(settingsWindow!)
    }

    func showHistory() {
        model.isHistoryOpen = true
        model.reloadDetailedHistory()
        historyWindow = historyWindow ?? makeCustom(title: "History",
                                                    view: HistoryView(model: model),
                                                    size: NSSize(width: 580, height: 740),
                                                    minSize: NSSize(width: 520, height: 520),
                                                    maxSize: NSSize(width: 720, height: 1000),
                                                    minimizable: true,
                                                    resizable: true,
                                                    autosaveName: "EkagraHistoryWindowV2")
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
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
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

enum SettingsTab: String, CaseIterable {
    case look, timer, shortcuts, sync

    var title: String {
        switch self {
        case .look: return "Look"
        case .timer: return "Timer"
        case .shortcuts: return "Shortcuts"
        case .sync: return "Sync"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var hotKeys = HotKeys.shared
    @ObservedObject private var login = LoginItem.shared
    @AppStorage("ekagra.settings.tab") private var tabRaw = SettingsTab.look.rawValue
    @State private var confirmReset = false
    @Environment(\.theme) private var t

    private var tab: SettingsTab { SettingsTab(rawValue: tabRaw) ?? .look }
    private var tabBinding: Binding<SettingsTab> {
        Binding(get: { tab }, set: { tabRaw = $0.rawValue })
    }

    private var hasCustomSettings: Bool {
        var current = model.settings
        current.syncMethod = EkagraSettings().syncMethod
        return current != EkagraSettings()
    }

    var body: some View {
        VStack(spacing: 0) {
            // Fixed 52 pt titlebar header: aligns vertically with macOS unified traffic lights
            // so scrolled content never collides with the Close / Minimize / Zoom controls.
            WindowTitleHeader(title: "Settings")
            Rectangle().fill(t.rim2.opacity(0.65)).frame(height: 1)

            ChipPicker(selection: tabBinding,
                       options: SettingsTab.allCases.map { ($0, $0.title) })
                .padding(.top, 12)
                .padding(.bottom, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch tab {
                    case .look: lookTab
                    case .timer: timerTab
                    case .shortcuts: shortcutsTab
                    case .sync: syncTab
                    }
                }
                .font(.system(size: 14))
                .foregroundStyle(t.fg)
                .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 22)
                .background(GlassScrollConfigurator(lightText: t.lightText))
            }
            .noTopScrollEdgeEffect()
            .clipped()
        }
        .onAppear { login.refresh() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.3, shadow: false)
        .ignoresSafeArea()
        .alert("Reset settings to defaults?", isPresented: $confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) { model.resetSettings() }
        } message: {
            Text("Restores theme, intervals, break alerts, and keyboard shortcuts to their defaults. Your focus history and sync folder will be kept.")
        }
    }

    @ViewBuilder private var lookTab: some View {
        let standardThemes = ThemeID.allCases.filter { $0 != .highContrast }

        GroupHeading(text: "Look")
        Well {
            WellRow(divider: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Theme")
                    VStack(spacing: 6) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                            ForEach(standardThemes, id: \.self) { id in
                                ThemeSwatch(id: id, selected: model.settings.theme == id) { model.settings.theme = id }
                            }
                        }
                        ThemeSwatch(id: .highContrast, selected: model.settings.theme == .highContrast, trailingNote: "Accessibility") {
                            model.settings.theme = .highContrast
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
                                   options: [(AppearanceChoice.system, "System"), (.light, "Light"), (.dark, "Dark")])
                    }
                }
            }
            WellRow {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Timer font")
                        Spacer()
                        Text(model.settings.clockFont?.title ?? "Theme default").foregroundStyle(t.muted)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ClockFontSwatch(title: "Default", font: nil, selected: model.settings.clockFont == nil) {
                            model.settings.clockFont = nil
                        }
                        ForEach(ClockFont.allCases, id: \.self) { f in
                            ClockFontSwatch(title: f.title, font: f, selected: model.settings.clockFont == f) {
                                model.settings.clockFont = f
                            }
                        }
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
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 6)], spacing: 6) {
                        chip("Default", selected: model.settings.timerStyle == nil) { model.settings.timerStyle = nil }
                        ForEach(TimerStyle.allCases, id: \.self) { s in
                            chip(s.title, selected: model.settings.timerStyle == s) { model.settings.timerStyle = s }
                        }
                    }
                }
            }
        }

        GroupHeading(text: "Dock & app icon")
        Well {
            WellRow(divider: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(AppIconStyle.allCases, id: \.self) { iconStyle in
                        AppIconChoiceButton(style: iconStyle, selected: model.settings.appIcon == iconStyle) {
                            model.settings.appIcon = iconStyle
                        }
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
            if login.needsApproval {
                WellRow {
                    HStack {
                        Text("Needs your approval in Login Items").font(.system(size: 12)).foregroundStyle(t.muted)
                        Spacer()
                        Button("Open Login Items…") { login.openSystemSettings() }
                            .buttonStyle(.themed(.glass, height: 28, fill: false)).fixedSize()
                    }
                }
            }
        }
    }

    @ViewBuilder private var timerTab: some View {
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
    }

    @ViewBuilder private var shortcutsTab: some View {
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
    }

    @ViewBuilder private var syncTab: some View {
        GroupHeading(text: "Sync and backup")
        ThemedSyncRows(model: model, sync: model.sync)
        note(SyncController.footnote)

        GroupHeading(text: "Defaults")
        Well {
            WellRow(divider: false) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reset settings")
                        Text("Restore theme, intervals, breaks, and shortcuts")
                            .font(.system(size: 12)).foregroundStyle(t.muted)
                    }
                    Spacer(minLength: 12)
                    Button("Reset…") { confirmReset = true }
                        .buttonStyle(.themed(.glass, height: 28, fill: false))
                        .fixedSize()
                        .disabled(!hasCustomSettings)
                }
            }
        }

        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
            let text = build.map { "Ekagra \(version) (\($0))" } ?? "Ekagra \(version)"
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(t.dim)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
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
            KosmaSlider(title: title, value: value, range: range, step: step, unit: unit)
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
    var trailingNote: String?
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
                if let trailingNote {
                    Text(trailingNote)
                        .font(.system(size: 11))
                        .foregroundStyle(t.muted)
                }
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

/// Live numeral preview chip for Settings → Look → Timer font.
struct ClockFontSwatch: View {
    var title: String
    var font: ClockFont?
    var selected: Bool
    var action: () -> Void
    @Environment(\.theme) private var t

    private var previewFont: Font {
        guard let font else { return t.num(19) }
        switch font {
        case .system: return .system(size: 19, weight: .medium)
        case .condensed: return .system(size: 21, weight: .medium).width(.condensed)
        case .serif: return .system(size: 19, weight: .regular, design: .serif)
        case .mono: return .system(size: 16.5, weight: .regular, design: .monospaced)
        case .rounded: return .system(size: 18, weight: .semibold, design: .rounded)
        case .ultraLight: return .system(size: 20, weight: .ultraLight)
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                (Text("18") + (font == .serif ? Text(":42").foregroundColor(t.dim).italic() : Text(":42").foregroundColor(t.dim)))
                    .font(previewFont)
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(height: 24)
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? t.fg : t.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 4)
            .foregroundStyle(t.fg)
            .background(selected ? t.row.opacity(t.rowFg == nil ? 1 : 0.16) : t.glass,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(selected ? t.controlColor : t.rim2, lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Visual macOS squircle picker tile for Settings → Look → Dock & app icon.
struct AppIconChoiceButton: View {
    var style: AppIconStyle
    var selected: Bool
    var action: () -> Void
    @Environment(\.theme) private var t

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                AppIconArtwork(style: style)
                    .frame(width: 48, height: 48)
                    .shadow(color: .black.opacity(t.dark ? 0.42 : 0.16), radius: 5, y: 3)
                Text(style.title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? t.fg : t.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
            .background(selected ? t.row.opacity(t.rowFg == nil ? 1 : 0.16) : .clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? t.controlColor : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
    @Environment(\.theme) private var t

    init(model: AppModel) {
        self.model = model
        _sync = ObservedObject(wrappedValue: model.sync)
    }

    private var range: HistoryRange { HistoryRange(rawValue: rangeRaw) ?? .week }
    private var rangeBinding: Binding<HistoryRange> {
        Binding(get: { range }, set: { rangeRaw = $0.rawValue })
    }

    private var weekStats: PeriodStats { PeriodStats(days: model.week, previousMinutes: model.previousWeekMinutes) }
    private var monthStats: PeriodStats { PeriodStats(days: model.monthDays, previousMinutes: model.previousMonthMinutes) }

    var body: some View {
        VStack(spacing: 0) {
            WindowTitleHeader(title: "History")
            Rectangle().fill(t.rim2.opacity(0.65)).frame(height: 1)

            ScrollView {
                VStack(spacing: 12) {
                    ChipPicker(selection: rangeBinding,
                               options: HistoryRange.allCases.map { ($0, $0.title) })

                    switch range {
                    case .today: todaySection
                    case .week: weekSection
                    case .month: monthSection
                    case .all: allTimeSection
                    }

                    Text("\(sync.shortStatus(model.settings.syncMethod, iCloud: model.store.status)) · A paused interval counts the time that ran.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(t.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 20)
                .background(GlassScrollConfigurator(lightText: t.lightText))
            }
            .noTopScrollEdgeEffect()
            .clipped()
        }
        .onAppear { model.reloadDetailedHistory() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.45, shadow: false)
        .ignoresSafeArea()
    }

    // MARK: Today

    private var todaySection: some View {
        let day = model.today
        let sessions = model.todaySessions
        let avgSession = day.focusCount > 0 ? day.minutes / day.focusCount : 0
        let currentHour = Calendar.current.component(.hour, from: Date())
        let chartCaption: String = {
            if let h = hoveredHour, h < model.todayHours.count {
                let s = model.todayHours[h]
                return "\(Self.hourLabel(h)) · \(HistoryMath.duration(minutes: s.minutes)) · \(s.focusCount) focus"
            }
            return "Activity by hour"
        }()

        return VStack(spacing: 12) {
            heroHeader(
                pillText: day.focusCount == 0 ? "No focus finished yet" : "\(day.focusCount) focus interval\(day.focusCount == 1 ? "" : "s") today",
                trend: nil,
                subtitle: Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                minutes: day.minutes
            )

            Well {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(chartCaption).font(.system(size: 12, weight: .medium)).foregroundStyle(hoveredHour != nil ? t.fg : t.muted)
                        Spacer()
                        Text("24 h").font(.system(size: 11)).foregroundStyle(t.dim)
                    }
                    TodayHourlyChart(hours: model.todayHours, currentHour: currentHour, hoveredHour: $hoveredHour)
                        .frame(height: 104)
                    HStack {
                        Text("12a"); Spacer(); Text("6a"); Spacer(); Text("12p"); Spacer(); Text("6p"); Spacer(); Text("11p")
                    }
                    .font(.system(size: 10)).foregroundStyle(t.muted).monospacedDigit()
                }
                .padding(14)
            }

            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Focus intervals", value: Text("\(day.focusCount)"),
                             note: avgSession > 0 ? "avg \(avgSession) min each" : "skipped ones don't count", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Current streak",
                             value: Num.value("\(model.streaks.current)", unit: model.streaks.current == 1 ? " day" : " days", dim: t.dim),
                             note: model.streaks.best > 0 ? "best \(model.streaks.best) day\(model.streaks.best == 1 ? "" : "s")" : "start your streak today", compact: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                GroupHeading(text: "Today's sessions")
                Well {
                    if sessions.isEmpty {
                        WellRow(divider: false) {
                            Text("Completed focus stretches for today will appear here.")
                                .font(.system(size: 13)).foregroundStyle(t.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        ForEach(Array(sessions.enumerated()), id: \.offset) { i, entry in
                            let mins = max(1, Int((entry.seconds / 60).rounded()))
                            WellRow(divider: i > 0) {
                                HStack(spacing: 10) {
                                    Circle().fill(entry.countsAsInterval ? t.focus : t.brk).frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(entry.start.formatted(date: .omitted, time: .shortened)) – \(entry.end.formatted(date: .omitted, time: .shortened))")
                                            .font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(t.fg)
                                        if !entry.label.isEmpty || !entry.countsAsInterval {
                                            Text(entry.label.isEmpty ? "+5 min extension" : entry.label)
                                                .font(.system(size: 11.5)).foregroundStyle(t.muted).lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Text(HistoryMath.duration(minutes: mins))
                                        .font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(t.muted)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Week

    private var weekSection: some View {
        let s = weekStats
        let activeDays = model.week.filter { $0.minutes > 0 }.count
        let dailyAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let chartCaption: String = {
            if let idx = hoveredWeekIndex, idx < model.week.count {
                let d = model.week[idx]
                let label = idx == model.week.count - 1 ? "Today" : d.day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                return "\(label) · \(HistoryMath.duration(minutes: d.minutes)) · \(d.focusCount) focus"
            }
            return t.chart == .dots ? "Each dot is 10 minutes of focus" : "Minutes of focus per day"
        }()

        return VStack(spacing: 12) {
            heroHeader(
                pillText: s.trend.map { "\(abs($0))% vs last week" } ?? "Last 7 days",
                trend: s.trend,
                subtitle: "Last 7 days",
                minutes: s.totalMinutes
            )

            Well {
                VStack(alignment: .leading, spacing: 8) {
                    Text(chartCaption)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hoveredWeekIndex != nil ? t.fg : t.muted)
                    WeekChart(days: model.week, hoveredIndex: $hoveredWeekIndex).frame(height: 134)
                    HStack(spacing: 0) {
                        ForEach(Array(model.week.enumerated()), id: \.offset) { i, d in
                            let isToday = i == model.week.count - 1
                            Text(isToday ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.system(size: 11, weight: isToday || hoveredWeekIndex == i ? .semibold : .regular))
                                .foregroundStyle(isToday || hoveredWeekIndex == i ? t.fg : t.muted)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(14)
            }

            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Focus intervals", value: Text("\(s.totalCount)"), note: "skipped ones don't count", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best day", value: Num.duration(minutes: s.best?.minutes ?? 0, dim: t.dim), note: s.bestWeekdayNote, compact: true)
                }
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Active-day average", value: Num.duration(minutes: dailyAvg, dim: t.dim),
                             note: "\(activeDays) of 7 days active", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Current streak",
                             value: Num.value("\(model.streaks.current)", unit: model.streaks.current == 1 ? " day" : " days", dim: t.dim),
                             note: model.streaks.best > 0 ? "best \(model.streaks.best) day\(model.streaks.best == 1 ? "" : "s")" : "no streak yet", compact: true)
                }
            }
        }
    }

    // MARK: Month

    private var monthSection: some View {
        let s = monthStats
        let activeDays = model.monthDays.filter { $0.minutes > 0 }.count
        let activeAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let intervalAvg = s.totalCount > 0 ? s.totalMinutes / s.totalCount : 0
        let caption: String = {
            if let d = hoveredMonthDay {
                return "\(d.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(HistoryMath.duration(minutes: d.minutes)) · \(d.focusCount) focus"
            }
            return "Hover a day for details"
        }()

        return VStack(spacing: 12) {
            heroHeader(
                pillText: s.trend.map { "\(abs($0))% vs prior 30 days" } ?? "Last 30 days",
                trend: s.trend,
                subtitle: "Last 30 days",
                minutes: s.totalMinutes
            )

            Well {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(caption).font(.system(size: 12, weight: .medium)).foregroundStyle(hoveredMonthDay != nil ? t.fg : t.muted)
                        Spacer()
                        Text("\(activeDays)/30 days").font(.system(size: 11)).foregroundStyle(t.dim).monospacedDigit()
                    }
                    MonthHeatmap(days: model.monthDays, hoveredDay: $hoveredMonthDay)
                }
                .padding(14)
            }

            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Focus intervals", value: Text("\(s.totalCount)"),
                             note: intervalAvg > 0 ? "avg \(intervalAvg) min each" : "skipped ones don't count", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best day", value: Num.duration(minutes: s.best?.minutes ?? 0, dim: t.dim), note: s.bestDateNote, compact: true)
                }
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Active days", value: Num.value("\(activeDays)", unit: " of 30", dim: t.dim),
                             note: activeAvg > 0 ? "avg \(HistoryMath.duration(minutes: activeAvg))/day" : "no active days yet", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Current streak",
                             value: Num.value("\(model.streaks.current)", unit: model.streaks.current == 1 ? " day" : " days", dim: t.dim),
                             note: model.streaks.best > 0 ? "best \(model.streaks.best) day\(model.streaks.best == 1 ? "" : "s")" : "no streak yet", compact: true)
                }
            }
        }
    }

    // MARK: All Time

    private var allTimeSection: some View {
        let a = model.allTime
        let avgPerActiveDay = a.activeDays > 0 ? a.totalMinutes / a.activeDays : 0
        let sinceText = a.firstDay.map { "Since \($0.formatted(.dateTime.month(.abbreviated).year()))" } ?? "All time"
        let chartCaption: String = {
            if let idx = hoveredSixMonthIndex, idx < model.sixMonths.count {
                let m = model.sixMonths[idx]
                return "\(m.month.formatted(.dateTime.month(.wide).year())) · \(HistoryMath.duration(minutes: m.minutes)) · \(m.focusCount) focus · \(m.activeDays)d"
            }
            return "Last 6 months"
        }()

        return VStack(spacing: 12) {
            heroHeader(pillText: sinceText, trend: nil, subtitle: "All-time focus", minutes: a.totalMinutes)

            Well {
                VStack(alignment: .leading, spacing: 8) {
                    Text(chartCaption)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hoveredSixMonthIndex != nil ? t.fg : t.muted)
                    SixMonthChart(months: model.sixMonths, hoveredIndex: $hoveredSixMonthIndex).frame(height: 128)
                    HStack(spacing: 0) {
                        ForEach(Array(model.sixMonths.enumerated()), id: \.offset) { i, m in
                            let isCurrent = i == model.sixMonths.count - 1
                            Text(m.month.formatted(.dateTime.month(.abbreviated)))
                                .font(.system(size: 11, weight: isCurrent || hoveredSixMonthIndex == i ? .semibold : .regular))
                                .foregroundStyle(isCurrent || hoveredSixMonthIndex == i ? t.fg : t.muted)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(14)
            }

            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Total intervals", value: Text("\(a.totalCount)"),
                             note: a.activeDays > 0 ? "across \(a.activeDays) day\(a.activeDays == 1 ? "" : "s")" : "no focus yet", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best day ever",
                             value: Num.duration(minutes: a.bestDay?.minutes ?? 0, dim: t.dim),
                             note: a.bestDay.map { $0.day.formatted(.dateTime.month(.abbreviated).day().year()) } ?? "no focus yet", compact: true)
                }
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Active-day average", value: Num.duration(minutes: avgPerActiveDay, dim: t.dim),
                             note: "on days you focused", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best streak",
                             value: Num.value("\(model.streaks.best)", unit: model.streaks.best == 1 ? " day" : " days", dim: t.dim),
                             note: "current: \(model.streaks.current) day\(model.streaks.current == 1 ? "" : "s")", compact: true)
                }
            }
        }
    }

    private func heroHeader(pillText: String, trend: Int?, subtitle: String, minutes: Int) -> some View {
        VStack(spacing: 4) {
            Pill(text: pillText, dot: trend == nil ? t.focus : nil, trend: trend)
            Text(subtitle).font(.system(size: 12.5)).foregroundStyle(t.muted)
            Num.duration(minutes: minutes, dim: t.dim)
                .font(t.num(46)).tracking(46 * t.numeralTracking).monospacedDigit()
                .foregroundStyle(t.fg).themeNumerals(t.focus)
        }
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
