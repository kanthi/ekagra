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

/// The look of every Ekagra surface. See docs/product.md "Look" and design/themes.html.
public enum ThemeID: String, Codable, CaseIterable, Sendable {
    case aurora, glass, ink, midnight, forest, porcelain, highContrast

    public var title: String {
        switch self {
        case .aurora: return "Aurora Glass"
        case .glass: return "Glass"
        case .ink: return "Ink"
        case .midnight: return "Midnight"
        case .forest: return "Forest"
        case .porcelain: return "Porcelain"
        case .highContrast: return "High Contrast"
        }
    }

    /// How this theme draws the time unless the user picks another timer style.
    public var defaultTimer: TimerStyle {
        switch self {
        case .aurora: return .dots
        case .glass: return .ring
        case .ink: return .bar
        case .midnight: return .quietDots
        case .forest: return .leaves
        case .porcelain: return .ring
        case .highContrast: return .blocks
        }
    }

    /// Midnight is always dark; every other theme follows the appearance setting.
    public var pinnedDark: Bool { self == .midnight }

    /// Maps current `"glass"` and legacy `"appleGlass"` identifiers.
    public static func parse(_ raw: String) -> ThemeID? {
        if raw == "appleGlass" { return .glass }
        return ThemeID(rawValue: raw)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = try c.decode(String.self)
        guard let parsed = Self.parse(raw) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unknown theme \(raw)")
        }
        self = parsed
    }
}

/// Light, dark, or whatever macOS is set to.
public enum AppearanceChoice: String, Codable, CaseIterable, Sendable {
    case system, light, dark

    /// Resolves the choice against the system's current mode and the theme.
    public func isDark(systemDark: Bool, theme: ThemeID) -> Bool {
        if theme.pinnedDark { return true }
        switch self {
        case .system: return systemDark
        case .light: return false
        case .dark: return true
        }
    }
}

/// How the remaining time is drawn.
public enum TimerStyle: String, Codable, CaseIterable, Sendable {
    case dots, ring, halo, syncRing, hourglass, spheres, bar, quietDots, leaves, dial, blocks

    public var title: String {
        switch self {
        case .dots: return "Dots"
        case .ring: return "Ring"
        case .halo: return "Halo dial"
        case .syncRing: return "Sync ring"
        case .hourglass: return "Hourglass"
        case .spheres: return "3D spheres"
        case .bar: return "Bar"
        case .quietDots: return "Quiet dots"
        case .leaves: return "Leaves"
        case .dial: return "Dial"
        case .blocks: return "Blocks"
        }
    }
}

/// Optional clock numeral typeface override chosen in Settings.
public enum ClockFont: String, Codable, CaseIterable, Sendable {
    case system, condensed, serif, mono, rounded, ultraLight

    public var title: String {
        switch self {
        case .system: return "SF Display"
        case .condensed: return "Condensed"
        case .serif: return "Editorial"
        case .mono: return "Braun Mono"
        case .rounded: return "Rounded"
        case .ultraLight: return "Air"
        }
    }
}

/// Selectable macOS Dock & App icon style.
public enum AppIconStyle: String, Codable, CaseIterable, Sendable {
    case glassDial, meadow, prismHourglass, studioSteel, bindu, porcelainBead

    public var title: String {
        switch self {
        case .glassDial: return "Glass Dial"
        case .meadow: return "Meadow"
        case .prismHourglass: return "Prism"
        case .studioSteel: return "Studio"
        case .bindu: return "Bindu"
        case .porcelainBead: return "Porcelain"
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
    public var soundName: String = "Glass"

    public var menuBarDisplay: MenuBarDisplay = .glyphAndTime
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

    public var theme: ThemeID = .aurora
    public var appearance: AppearanceChoice = .system
    /// nil uses the theme's own timer style.
    public var timerStyle: TimerStyle?
    /// nil uses the theme's own numeral typeface.
    public var clockFont: ClockFont?
    /// Selectable Dock / app icon style.
    public var appIcon: AppIconStyle = .glassDial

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

    /// Keeps values inside the ranges the Settings sliders allow.
    public func clamped() -> EkagraSettings {
        var s = self
        s.focusMinutes = min(max(s.focusMinutes, 1), 120)
        s.shortBreakMinutes = min(max(s.shortBreakMinutes, 1), 30)
        s.longBreakMinutes = min(max(s.longBreakMinutes, 1), 60)
        s.roundsBeforeLongBreak = min(max(s.roundsBeforeLongBreak, 2), 8)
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
        menuBarDisplay = try c.decodeIfPresent(MenuBarDisplay.self, forKey: .menuBarDisplay) ?? d.menuBarDisplay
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
        timerStyle = (try? c.decodeIfPresent(TimerStyle.self, forKey: .timerStyle)) ?? nil
        clockFont = (try? c.decodeIfPresent(ClockFont.self, forKey: .clockFont)) ?? nil
        appIcon = (try? c.decodeIfPresent(AppIconStyle.self, forKey: .appIcon)) ?? d.appIcon
    }
}
