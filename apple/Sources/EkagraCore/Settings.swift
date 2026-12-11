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

/// Category grouping for Ekagra's offline synthesized focus soundscapes.
public enum SoundscapeCategory: String, Codable, CaseIterable, Sendable {
    case off
    case ambient
    case indian

    public var title: String {
        switch self {
        case .off: return "Off"
        case .ambient: return "Ambient & Nature"
        case .indian: return "Indian Instruments"
        }
    }
}

/// Offline procedurally synthesized soundscapes and Indian focus music (0 MB bundled audio).
public enum SoundscapeKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case off
    // Ambient & Nature
    case brownNoise
    case pinkNoise
    case softRain
    case oceanWaves
    case forestBreeze
    case monsoonNight
    // Indian Focus Instruments
    case tanpuraDrone
    case bansuriFlute
    case sitarRaga
    case santoorMist
    case tablaTanpura

    public var id: String { rawValue }

    public var category: SoundscapeCategory {
        switch self {
        case .off:
            return .off
        case .brownNoise, .pinkNoise, .softRain, .oceanWaves, .forestBreeze, .monsoonNight:
            return .ambient
        case .tanpuraDrone, .bansuriFlute, .sitarRaga, .santoorMist, .tablaTanpura:
            return .indian
        }
    }

    public var title: String {
        switch self {
        case .off: return "Off"
        case .brownNoise: return "Brown Noise"
        case .pinkNoise: return "Pink Noise"
        case .softRain: return "Soft Rain"
        case .oceanWaves: return "Ocean Waves"
        case .forestBreeze: return "Forest Breeze"
        case .monsoonNight: return "Monsoon Night"
        case .tanpuraDrone: return "Tanpura Drone"
        case .bansuriFlute: return "Bansuri Flute"
        case .sitarRaga: return "Sitar Alap"
        case .santoorMist: return "Santoor Shimmer"
        case .tablaTanpura: return "Tabla + Tanpura"
        }
    }

    public var subtitle: String {
        switch self {
        case .off: return "Silent focus"
        case .brownNoise: return "Deep waterfall rumble · ADHD favorite"
        case .pinkNoise: return "Balanced soft wind · masks chatter"
        case .softRain: return "Gentle filtered rainfall texture"
        case .oceanWaves: return "Slow rolling coastal tide"
        case .forestBreeze: return "Airy canopy wind & soft rustle"
        case .monsoonNight: return "Warm night rain & subtle cricket air"
        case .tanpuraDrone: return "Warm Sa–Pa drone with jawari shimmer"
        case .bansuriFlute: return "Bamboo flute in Raag Yaman over drone"
        case .sitarRaga: return "Plucked sympathetic strings & meend"
        case .santoorMist: return "Crystalline pentatonic cascades"
        case .tablaTanpura: return "Hypnotic soft Keherwa pulse & drone"
        }
    }

    public static let ambientCases: [SoundscapeKind] = [
        .brownNoise, .pinkNoise, .softRain, .oceanWaves, .forestBreeze, .monsoonNight,
    ]

    public static let indianCases: [SoundscapeKind] = [
        .tanpuraDrone, .bansuriFlute, .sitarRaga, .santoorMist, .tablaTanpura,
    ]
}

/// One-click focus / break rhythm presets.
public struct CadencePreset: Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var roundsBeforeLongBreak: Int

    public init(id: String, title: String, subtitle: String,
                focusMinutes: Int, shortBreakMinutes: Int, longBreakMinutes: Int, roundsBeforeLongBreak: Int) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.roundsBeforeLongBreak = roundsBeforeLongBreak
    }

    public static let all: [CadencePreset] = [
        CadencePreset(id: "pomodoro", title: "25 / 5", subtitle: "Classic Pomodoro",
                      focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15, roundsBeforeLongBreak: 4),
        CadencePreset(id: "engineering", title: "50 / 10", subtitle: "Deep Engineering",
                      focusMinutes: 50, shortBreakMinutes: 10, longBreakMinutes: 20, roundsBeforeLongBreak: 3),
        CadencePreset(id: "ultradian", title: "90 / 20", subtitle: "Ultradian Cycle",
                      focusMinutes: 90, shortBreakMinutes: 20, longBreakMinutes: 30, roundsBeforeLongBreak: 2),
        CadencePreset(id: "quickstart", title: "15 / 3", subtitle: "ADHD Quick Start",
                      focusMinutes: 15, shortBreakMinutes: 3, longBreakMinutes: 10, roundsBeforeLongBreak: 4),
    ]

    public func matches(_ settings: EkagraSettings) -> Bool {
        settings.focusMinutes == focusMinutes
            && settings.shortBreakMinutes == shortBreakMinutes
            && settings.longBreakMinutes == longBreakMinutes
            && settings.roundsBeforeLongBreak == roundsBeforeLongBreak
    }
}

/// Lightweight formatting helpers for optional `#tag · intention` focus labels.
public enum SessionTagFormatter {
    public static let presetTags = ["#coding", "#writing", "#design", "#study"]

    public static func format(tag: String, intention: String) -> String {
        let cleanTag = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanIntention = intention
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let combined: String
        switch (cleanTag.isEmpty, cleanIntention.isEmpty) {
        case (true, true): combined = ""
        case (false, true): combined = cleanTag
        case (true, false): combined = cleanIntention
        case (false, false): combined = "\(cleanTag) · \(cleanIntention)"
        }
        return String(combined.prefix(HistoryRecord.maxLabelLength))
    }

    public static func parse(_ label: String) -> (tag: String, intention: String) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return ("", trimmed) }
        if let range = trimmed.range(of: " · ") {
            let tag = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let intention = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            return (tag, intention)
        }
        if let space = trimmed.firstIndex(of: " ") {
            let tag = String(trimmed[..<space])
            let rest = String(trimmed[trimmed.index(after: space)...]).trimmingCharacters(in: .whitespaces)
            return (tag, rest)
        }
        return (trimmed, "")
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

    // MARK: - Track 1: Sensory & Flow (all OFF by default)
    /// Offline synthesized ambient noise or Indian focus instrument playing during focus.
    public var soundscape: SoundscapeKind = .off
    /// Ambient soundscape volume (0.1...1.0), independent of chime volume.
    public var soundscapeVolume: Double = 0.35
    /// Gently fade soundscapes out during breaks and pauses, fading back in when focus resumes.
    public var soundscapeFadeOnBreak: Bool = true
    /// Optional 4s Inhale / 6s Exhale emerald breathing halo pacer on the Break screen.
    public var breathingBreakHalo: Bool = false

    // MARK: - Track 2: ADHD & Visibility (all OFF by default)
    /// Dynamic Notch Pill hugging the MacBook Pro/Air camera notch (visible even in full-screen Spaces).
    public var notchPillEnabled: Bool = false
    /// Floating translucent Aura HUD pill over full-screen apps.
    public var ghostHudEnabled: Bool = false
    /// Resting opacity of the Floating Ghost HUD (0.15...0.95); blooms to 100% on hover.
    public var ghostHudOpacity: Double = 0.35
    /// When on, the Ghost HUD ignores mouse clicks so you can click directly through it.
    public var ghostHudClickThrough: Bool = false

    // MARK: - Track 3: Workflow & Data (all OFF by default)
    /// Show the optional compact tag pills & 1-line intention bar on the Start Panel.
    public var sessionTagsEnabled: Bool = false
    /// Write completed focus sessions to a dedicated "Ekagra" Apple Calendar (write-only EventKit).
    public var calendarLoggingEnabled: Bool = false
    /// Auto-append completed focus sessions to `YYYY-MM-DD.md` inside a user-picked Obsidian folder.
    public var obsidianAutoAppendEnabled: Bool = false
    /// Optional Apple Shortcut names triggered automatically on timer transitions (empty = off).
    public var shortcutOnFocusStart: String = ""
    public var shortcutOnBreakStart: String = ""
    public var shortcutOnFocusComplete: String = ""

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
        s.soundVolume = s.soundVolume.isFinite ? min(max(s.soundVolume, 0.1), 1.0) : 0.7
        s.soundscapeVolume = s.soundscapeVolume.isFinite ? min(max(s.soundscapeVolume, 0.1), 1.0) : 0.35
        s.ghostHudOpacity = s.ghostHudOpacity.isFinite ? min(max(s.ghostHudOpacity, 0.15), 0.95) : 0.35
        if s.soundName.count > 64 { s.soundName = String(s.soundName.prefix(64)) }
        s.shortcutOnFocusStart = Self.cleanShortcutName(s.shortcutOnFocusStart)
        s.shortcutOnBreakStart = Self.cleanShortcutName(s.shortcutOnBreakStart)
        s.shortcutOnFocusComplete = Self.cleanShortcutName(s.shortcutOnFocusComplete)
        let validActions = Set(ShortcutAction.allCases.map(\.rawValue))
        var cleanShortcuts: [String: KeyCombo] = [:]
        for (k, var v) in s.shortcuts where validActions.contains(k) {
            if v.display.count > 32 { v.display = String(v.display.prefix(32)) }
            cleanShortcuts[k] = v
        }
        s.shortcuts = cleanShortcuts
        return s
    }

    /// Applies one of the built-in quick cadence presets cleanly.
    public mutating func apply(preset: CadencePreset) {
        focusMinutes = preset.focusMinutes
        shortBreakMinutes = preset.shortBreakMinutes
        longBreakMinutes = preset.longBreakMinutes
        roundsBeforeLongBreak = preset.roundsBeforeLongBreak
    }

    private static func cleanShortcutName(_ raw: String) -> String {
        let singleLine = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(singleLine.prefix(100))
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
        soundscape = (try? c.decodeIfPresent(SoundscapeKind.self, forKey: .soundscape)) ?? d.soundscape
        soundscapeVolume = (try? c.decodeIfPresent(Double.self, forKey: .soundscapeVolume)) ?? d.soundscapeVolume
        soundscapeFadeOnBreak = (try? c.decodeIfPresent(Bool.self, forKey: .soundscapeFadeOnBreak)) ?? d.soundscapeFadeOnBreak
        breathingBreakHalo = (try? c.decodeIfPresent(Bool.self, forKey: .breathingBreakHalo)) ?? d.breathingBreakHalo
        notchPillEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .notchPillEnabled)) ?? d.notchPillEnabled
        ghostHudEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .ghostHudEnabled)) ?? d.ghostHudEnabled
        ghostHudOpacity = (try? c.decodeIfPresent(Double.self, forKey: .ghostHudOpacity)) ?? d.ghostHudOpacity
        ghostHudClickThrough = (try? c.decodeIfPresent(Bool.self, forKey: .ghostHudClickThrough)) ?? d.ghostHudClickThrough
        sessionTagsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .sessionTagsEnabled)) ?? d.sessionTagsEnabled
        calendarLoggingEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .calendarLoggingEnabled)) ?? d.calendarLoggingEnabled
        obsidianAutoAppendEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .obsidianAutoAppendEnabled)) ?? d.obsidianAutoAppendEnabled
        shortcutOnFocusStart = (try? c.decodeIfPresent(String.self, forKey: .shortcutOnFocusStart)) ?? d.shortcutOnFocusStart
        shortcutOnBreakStart = (try? c.decodeIfPresent(String.self, forKey: .shortcutOnBreakStart)) ?? d.shortcutOnBreakStart
        shortcutOnFocusComplete = (try? c.decodeIfPresent(String.self, forKey: .shortcutOnFocusComplete)) ?? d.shortcutOnFocusComplete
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
        timerFont = (try? c.decodeIfPresent(TimerFont.self, forKey: .timerFont)) ?? d.timerFont
        timerStyle = (try? c.decodeIfPresent(TimerStyle.self, forKey: .timerStyle)) ?? nil
    }
}
