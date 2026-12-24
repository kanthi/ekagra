import Foundation

/// How Ekagra tells you a break has arrived.
public enum BreakAlert: String, Codable, CaseIterable, Sendable {
    case fullScreen
    case notification
}

/// What the menu-bar item shows.
public enum MenuBarDisplay: String, Codable, CaseIterable, Sendable {
    case glyphAndTime
    case glyphOnly
    case timeOnly
}

/// Dock overrides are local to this Mac. Relay uses the native bundle icon.
public enum DockIcon: String, Codable, CaseIterable, Sendable {
    case relay, crystal, studio, porcelain, carbon, signal, ghost, walnut
}

/// The single unified Ekagra theme (Aura Prism Bento Liquid Glass).
public enum ThemeID: String, Codable, CaseIterable, Sendable {
    case aura

    public var title: String { "Aura" }

    /// The single timer presentation used everywhere.
    public var defaultTimer: TimerStyle { .halo }

    /// Aura follows the user's System / Light / Dark appearance choice.
    public var pinnedDark: Bool { false }
}

/// Light, dark, or whatever macOS is set to.
public enum AppearanceChoice: String, Codable, CaseIterable, Sendable {
    case system, light, dark

    /// Resolves the choice against the system's current mode.
    public func isDark(systemDark: Bool, theme: ThemeID = .aura) -> Bool {
        if theme.pinnedDark { return true }
        switch self {
        case .system: return systemDark
        case .light: return false
        case .dark: return true
        }
    }
}

/// How the remaining time is drawn — Halo Circle everywhere.
public enum TimerStyle: String, Codable, CaseIterable, Sendable {
    case halo

    public var title: String { "Halo Circle" }
}

/// Numeral style used inside timer clocks across the app.
public enum TimerFont: String, Codable, CaseIterable, Sendable {
    case dotMatrix
    case rounded
    case ultraLight
    case mono
    case hairline
    case serif

    public var title: String {
        switch self {
        case .dotMatrix: return "Aura Dot Matrix"
        case .rounded: return "SF Pro Rounded"
        case .ultraLight: return "SF Pro Ultra-Light"
        case .mono: return "SF Mono Light"
        case .hairline: return "Hairline Segment"
        case .serif: return "New York Serif"
        }
    }
}

/// Something a global keyboard shortcut can do.
public enum ShortcutAction: String, Codable, CaseIterable, Sendable {
    case toggle, skip, panel, delay

    public var title: String {
        switch self {
        case .toggle: return "Start or pause"
        case .skip: return "Skip to the next interval"
        case .panel: return "Show or hide the panel"
        case .delay: return "+5 min before the break"
        }
    }
}

/// A key plus modifiers. `modifiers` uses the Carbon hot-key mask (⌘ 256, ⇧ 512, ⌥ 2048, ⌃ 4096)
/// and `keyCode` the virtual key code, so the app can register it without translation.
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    /// What Settings shows, e.g. "⌃⌥Space".
    public var display: String

    public init(keyCode: UInt32, modifiers: UInt32, display: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.display = display
    }

    public static let command: UInt32 = 256, shift: UInt32 = 512, option: UInt32 = 2048, control: UInt32 = 4096
}

/// Every user choice. Stored as JSON in UserDefaults; carried in backups and in folder sync files.
public struct EkagraSettings: Codable, Equatable, Sendable {
    public var focusMinutes: Int = 25
    public var shortBreakMinutes: Int = 5
    public var longBreakMinutes: Int = 15
    /// A long break comes after this many focus intervals.
    public var roundsBeforeLongBreak: Int = 4

    public var breakAlert: BreakAlert = .fullScreen
    /// A small card 10 seconds before a break that closes itself after about 3 seconds.
    public var headsUp: Bool = true
    public var autoStartBreaks: Bool = false
    public var autoStartFocus: Bool = false
    public var playSound: Bool = true
    public var soundName: String = "Aura Bowl"
    /// Chime volume (0.1...1.0), independent of macOS system alert volume.
    public var soundVolume: Double = 0.7
    /// When on, focus counts up past 00:00 (Flowtime) instead of interrupting immediately.
    public var overtimeMode: Bool = false
    /// When on, full-screen breaks wait while a microphone or camera is active (calls/meetings).
    public var smartPauseOnCall: Bool = true
    /// Auto-pause a running focus interval after this many minutes of input inactivity (0 = off).
    public var idlePauseMinutes: Int = 0

    public var ghostHudEnabled = true
    public var ghostHudCompact = false
    public var ghostHudOpacity = 0.85
    public var ghostHudClickThrough = false
    public var menuBarDisplay: MenuBarDisplay = .glyphAndTime
    public var dockIcon: DockIcon = .relay
    /// How this Mac syncs. Never taken from another Mac's settings.
    public var syncMethod: SyncMethod = .off

    /// Global shortcuts by `ShortcutAction` raw value. A missing action has no shortcut.
    public var shortcuts: [String: KeyCombo] = EkagraSettings.defaultShortcuts

    /// ⌃⌥Space starts or pauses, ⌃⌥E shows the panel, ⌃⌥S skips. +5 min has none until you set one.
    public static let defaultShortcuts: [String: KeyCombo] = [
        ShortcutAction.toggle.rawValue: KeyCombo(keyCode: 49, modifiers: control | option, display: "⌃⌥Space"),
        ShortcutAction.panel.rawValue: KeyCombo(keyCode: 14, modifiers: control | option, display: "⌃⌥E"),
        ShortcutAction.skip.rawValue: KeyCombo(keyCode: 1, modifiers: control | option, display: "⌃⌥S"),
    ]
    private static let control = KeyCombo.control, option = KeyCombo.option

    public func shortcut(for action: ShortcutAction) -> KeyCombo? { shortcuts[action.rawValue] }

    /// Sets or clears a shortcut. A combo already used by another action moves to this one.
    public mutating func setShortcut(_ combo: KeyCombo?, for action: ShortcutAction) {
        if let combo {
            for (k, v) in shortcuts where v.keyCode == combo.keyCode && v.modifiers == combo.modifiers { shortcuts[k] = nil }
        }
        shortcuts[action.rawValue] = combo
    }

    public var theme: ThemeID = .aura
    public var appearance: AppearanceChoice = .system
    /// Numeral font style used in timers across Panel, Break, Menu, and Heads-Up.
    public var timerFont: TimerFont = .dotMatrix
    /// Retained as nil for sync compatibility; `effectiveTimer` is always `.halo`.
    public var timerStyle: TimerStyle?

    /// The timer style in effect.
    public var effectiveTimer: TimerStyle { timerStyle ?? theme.defaultTimer }

    public init() {}

    /// Seconds in one "minute" of interval length. 60 normally; test runs in the VM shrink it
    /// (EKAGRA_SECONDS_PER_MINUTE) so a whole cycle plays out in a minute or two.
    nonisolated(unsafe) public static var secondsPerMinute: TimeInterval = 60

    /// Length in seconds of an interval of this kind.
    public func seconds(for kind: IntervalKind) -> TimeInterval {
        let m = Self.secondsPerMinute
        switch kind {
        case .focus: return TimeInterval(focusMinutes) * m
        case .shortBreak: return TimeInterval(shortBreakMinutes) * m
        case .longBreak: return TimeInterval(longBreakMinutes) * m
        }
    }

    /// Keeps values inside the ranges the Settings sliders allow and bounds untrusted strings/collections.
    public func clamped() -> EkagraSettings {
        var s = self
        s.focusMinutes = min(max(s.focusMinutes, 1), 120)
        s.shortBreakMinutes = min(max(s.shortBreakMinutes, 1), 30)
        s.longBreakMinutes = min(max(s.longBreakMinutes, 1), 60)
        s.roundsBeforeLongBreak = min(max(s.roundsBeforeLongBreak, 2), 8)
        s.idlePauseMinutes = min(max(s.idlePauseMinutes, 0), 30)
        s.ghostHudOpacity = s.ghostHudOpacity.isFinite ? min(max(s.ghostHudOpacity, 0.15), 1) : 0.85
        s.soundVolume = s.soundVolume.isFinite ? min(max(s.soundVolume, 0.1), 1.0) : 0.7
        if s.soundName.count > 64 { s.soundName = String(s.soundName.prefix(64)) }
        let validActions = Set(ShortcutAction.allCases.map(\.rawValue))
        var cleanShortcuts: [String: KeyCombo] = [:]
        for (k, var v) in s.shortcuts where validActions.contains(k) {
            if v.display.count > 32 { v.display = String(v.display.prefix(32)) }
            cleanShortcuts[k] = v
        }
        s.shortcuts = cleanShortcuts
        return s
    }

    private enum LegacyKeys: String, CodingKey { case syncWithICloud }

    // Decode leniently so new fields never wipe older saved settings.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = EkagraSettings()
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? d.focusMinutes
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? d.shortBreakMinutes
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? d.longBreakMinutes
        roundsBeforeLongBreak = try c.decodeIfPresent(Int.self, forKey: .roundsBeforeLongBreak) ?? d.roundsBeforeLongBreak
        breakAlert = try c.decodeIfPresent(BreakAlert.self, forKey: .breakAlert) ?? d.breakAlert
        headsUp = try c.decodeIfPresent(Bool.self, forKey: .headsUp) ?? d.headsUp
        autoStartBreaks = try c.decodeIfPresent(Bool.self, forKey: .autoStartBreaks) ?? d.autoStartBreaks
        autoStartFocus = try c.decodeIfPresent(Bool.self, forKey: .autoStartFocus) ?? d.autoStartFocus
        playSound = try c.decodeIfPresent(Bool.self, forKey: .playSound) ?? d.playSound
        soundName = try c.decodeIfPresent(String.self, forKey: .soundName) ?? d.soundName
        soundVolume = (try? c.decodeIfPresent(Double.self, forKey: .soundVolume)) ?? d.soundVolume
        overtimeMode = (try? c.decodeIfPresent(Bool.self, forKey: .overtimeMode)) ?? d.overtimeMode
        smartPauseOnCall = (try? c.decodeIfPresent(Bool.self, forKey: .smartPauseOnCall)) ?? d.smartPauseOnCall
        idlePauseMinutes = (try? c.decodeIfPresent(Int.self, forKey: .idlePauseMinutes)) ?? d.idlePauseMinutes
        ghostHudEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .ghostHudEnabled)) ?? d.ghostHudEnabled
        ghostHudCompact = (try? c.decodeIfPresent(Bool.self, forKey: .ghostHudCompact)) ?? d.ghostHudCompact
        ghostHudOpacity = (try? c.decodeIfPresent(Double.self, forKey: .ghostHudOpacity)) ?? d.ghostHudOpacity
        ghostHudClickThrough = (try? c.decodeIfPresent(Bool.self, forKey: .ghostHudClickThrough)) ?? d.ghostHudClickThrough
        menuBarDisplay = try c.decodeIfPresent(MenuBarDisplay.self, forKey: .menuBarDisplay) ?? d.menuBarDisplay
        dockIcon = (try? c.decodeIfPresent(DockIcon.self, forKey: .dockIcon)) ?? d.dockIcon
        if let m = try? c.decodeIfPresent(SyncMethod.self, forKey: .syncMethod) {
            syncMethod = m
        } else {
            // Settings saved before 0.2 had a single iCloud switch.
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            syncMethod = (try? legacy.decodeIfPresent(Bool.self, forKey: .syncWithICloud)) == true ? .iCloud : d.syncMethod
        }
        shortcuts = (try? c.decodeIfPresent([String: KeyCombo].self, forKey: .shortcuts)) ?? d.shortcuts
        // Unknown values (say, a theme from a newer version arriving through iCloud) fall back to the defaults.
        theme = (try? c.decodeIfPresent(ThemeID.self, forKey: .theme)) ?? d.theme
        appearance = (try? c.decodeIfPresent(AppearanceChoice.self, forKey: .appearance)) ?? d.appearance
        timerFont = (try? c.decodeIfPresent(TimerFont.self, forKey: .timerFont)) ?? d.timerFont
        timerStyle = (try? c.decodeIfPresent(TimerStyle.self, forKey: .timerStyle)) ?? nil
    }
}
