import AppKit
import EkagraCore
import SwiftUI

// Seven looks for the same timer (design/themes.html). A theme is a set of colours, a surface
// (glass over the desktop, a solid slab, or the system's own glass), a numeral face and a timer style.
// Every theme has a light and a dark version; Midnight is always dark.

/// One theme, resolved for Light or Dark Mode.
struct Theme {
    enum Surface {
        /// Frosted glass over the desktop: blur, then a tint, then a white sheen.
        case glass(tint: Color, opacity: Double, sheen: Double)
        /// An opaque slab, top to bottom.
        case solid([Color])
        /// macOS's own glass (Liquid Glass on macOS 26, the popover material before that).
        case system
    }
    enum Chart { case dots, bars }
    enum Numerals { case system(Font.Weight), condensed(Font.Weight), serif(Font.Weight), mono(Font.Weight), rounded(Font.Weight), custom(String) }

    var id: ThemeID = .aurora
    var dark = true
    var timer: TimerStyle = .dots
    var clockFont: ClockFont?
    var surface: Surface = .solid([.black])

    var fg = Color.white
    var muted = Color.white.opacity(0.7)
    var dim = Color.white.opacity(0.45)
    var focus = Color(hex: 0xFF6A4A)
    var brk = Color(hex: 0x48B4DC)
    /// Switches and other controls; nil uses the focus colour.
    var control: Color?
    /// Unlit timer marks.
    var track = Color.white.opacity(0.15)
    /// Neutral metallic tint (e.g. Porcelain's off switch).
    var metal = Color.white

    var tile = Color.white.opacity(0.1)
    var tileA = Color.clear, tileB = Color.clear, tileC = Color.clear
    var blob = 0.0

    var rim = Color.white.opacity(0.3)
    var rimWidth: CGFloat = 1
    var rim2 = Color.white.opacity(0.16)
    /// The lit top edge of a card.
    var highlight = Color.clear
    var well = Color.black.opacity(0.2)
    var glass = Color.white.opacity(0.1)

    var buttonTop = Color.white, buttonBottom = Color.white, buttonFg = Color.black
    var buttonGlow = false
    var row = Color.white.opacity(0.14)
    var rowFg: Color?

    var glow = 0.0
    var shadow = 0.3
    /// A soft shadow under big numbers on bright glass.
    var numeralShadow: Color?

    var radius: CGFloat = 38
    var tileRadius: CGFloat = 26
    var buttonRadius: CGFloat = 999
    var numerals: Numerals = .system(.medium)
    var numeralTracking: CGFloat = -0.04
    /// Tint over the blurred desktop behind the full-screen break.
    var veil = Color.black.opacity(0.3)
    var chart: Chart = .dots
    /// True when text is light, so system controls should use their dark look.
    var lightText = true
    /// Glass theme's optical studio look: smoked translucent panes, diagonal studio sheen,
    /// directional specular white hairline rims, frosted pill highlights, and pure pill CTAs.
    var studioGlass = false
    /// Porcelain's materials: raised milky surfaces with glossy double rims, inset grooves,
    /// pastel glass orbs and a silver primary button. Components check this flag.
    var porcelain = false
    /// Top and bottom of a raised surface (Porcelain).
    var raisedTop = Color.clear, raisedBottom = Color.clear

    var scheme: ColorScheme { lightText ? .dark : .light }
    var controlColor: Color { control ?? focus }
    var selectedFg: Color { rowFg ?? fg }
    func accent(_ isBreak: Bool) -> Color { isBreak ? brk : focus }

    func num(_ size: CGFloat) -> Font {
        switch numerals {
        case .system(let w): return .system(size: size, weight: w)
        case .condensed(let w): return .system(size: size, weight: w).width(.condensed)
        case .serif(let w): return .system(size: size, weight: w, design: .serif)
        case .mono(let w): return .system(size: size, weight: w, design: .monospaced)
        case .rounded(let w): return .system(size: size, weight: w, design: .rounded)
        case .custom(let name): return .custom(name, size: size)
        }
    }

    static func make(_ id: ThemeID, dark: Bool, timer: TimerStyle?, clockFont: ClockFont? = nil) -> Theme {
        var t = Theme()
        t.id = id
        t.dark = id.pinnedDark || dark
        t.timer = timer ?? id.defaultTimer
        t.clockFont = clockFont
        switch id {
        case .aurora: aurora(&t)
        case .glass: glass(&t)
        case .ink: ink(&t)
        case .midnight: midnight(&t)
        case .forest: forest(&t)
        case .porcelain: porcelain(&t)
        case .highContrast: highContrast(&t)
        }
        if let f = clockFont {
            switch f {
            case .system:
                t.numerals = .system(.medium)
                t.numeralTracking = -0.04
            case .condensed:
                t.numerals = .condensed(.medium)
                t.numeralTracking = -0.01
            case .serif:
                t.numerals = .serif(.regular)
                t.numeralTracking = -0.025
            case .mono:
                t.numerals = .mono(.regular)
                t.numeralTracking = -0.05
            case .rounded:
                t.numerals = .rounded(.semibold)
                t.numeralTracking = -0.035
            case .ultraLight:
                t.numerals = .system(.ultraLight)
                t.numeralTracking = -0.02
            }
        }
        return t
    }

    // MARK: - The themes

    private static func w(_ a: Double) -> Color { .white.opacity(a) }
    private static func b(_ a: Double) -> Color { .black.opacity(a) }

    /// Frosted navy glass lit from inside; coral for focus, cyan for breaks. Light text in both modes.
    private static func aurora(_ t: inout Theme) {
        let d = t.dark
        t.surface = .glass(tint: Color(hex: 0x090F21), opacity: d ? 0.46 : 0.42, sheen: d ? 0.09 : 0.16)
        t.fg = Color(hex: 0xEEF3FB); t.muted = Color(hex: d ? 0xDCE3F5 : 0xEDF2FC, d ? 0.74 : 0.84); t.dim = w(d ? 0.45 : 0.54)
        t.focus = Color(hex: 0xFF6A4A); t.brk = Color(hex: 0x48B4DC)
        t.track = w(d ? 0.13 : 0.2)
        t.tile = d ? w(0.1) : Color(hex: 0x091124, 0.15); t.tileA = Color(hex: 0x48B4DC); t.tileB = Color(hex: 0xF0707A); t.tileC = Color(hex: 0xA397D6)
        t.blob = d ? 0.26 : 0.22
        t.rim = w(d ? 0.3 : 0.56); t.rim2 = w(d ? 0.16 : 0.34); t.highlight = w(d ? 0.2 : 0.42)
        t.well = d ? b(0.22) : Color(hex: 0x091124, 0.14); t.glass = d ? w(0.1) : Color(hex: 0x091124, 0.14)
        t.buttonTop = .white; t.buttonBottom = Color(hex: 0xDFE8F5); t.buttonFg = Color(hex: 0x0B1020); t.buttonGlow = true
        t.row = w(d ? 0.14 : 0.24)
        t.glow = d ? 0.36 : 0.28; t.shadow = d ? 0.5 : 0.3
        t.numeralShadow = d ? nil : Color(hex: 0x0A1230, 0.35)
        t.veil = Color(hex: 0x090F21, d ? 0.34 : 0.22)
        t.chart = .dots; t.lightText = true
    }

    /// Studio smoked glass: frosted translucent lens with diagonal studio sheen, directional
    /// specular hairline rims, frosted pill highlights, cobalt accent, and crisp pill CTAs.
    private static func glass(_ t: inout Theme) {
        let d = t.dark
        t.studioGlass = true
        t.surface = .glass(tint: Color(hex: d ? 0x1A1D22 : 0xF5F7FA),
                           opacity: d ? 0.48 : 0.48,
                           sheen: d ? 0.11 : 0.30)
        t.fg = d ? w(0.95) : Color(hex: 0x13161C)
        t.muted = d ? w(0.62) : Color(hex: 0x13161C, 0.56)
        t.dim = d ? w(0.36) : Color(hex: 0x13161C, 0.34)
        t.focus = Color(hex: d ? 0x5C9BFF : 0x2F6FED)
        t.brk = Color(hex: d ? 0x5CE0C8 : 0x169E85)
        t.control = Color(hex: d ? 0x4C8DFF : 0x2F6FED)
        t.track = d ? w(0.14) : b(0.08)
        t.metal = d ? w(0.75) : Color(hex: 0x4E5766)
        t.tile = d ? w(0.07) : w(0.46)
        t.blob = 0
        t.rim = d ? w(0.28) : w(0.86)
        t.rimWidth = 1
        t.rim2 = d ? w(0.15) : b(0.09)
        t.highlight = d ? w(0.48) : .white
        t.well = d ? b(0.26) : w(0.42)
        t.glass = d ? w(0.11) : w(0.58)
        if d {
            t.buttonTop = .white
            t.buttonBottom = Color(hex: 0xE8EEF5)
            t.buttonFg = Color(hex: 0x12151B)
        } else {
            t.buttonTop = Color(hex: 0x181C24)
            t.buttonBottom = Color(hex: 0x2A313E)
            t.buttonFg = .white
        }
        t.buttonGlow = true
        t.row = d ? w(0.18) : w(0.78)
        t.rowFg = t.fg
        t.glow = d ? 0.14 : 0.10
        t.shadow = d ? 0.55 : 0.22
        t.radius = 30
        t.tileRadius = 22
        t.numerals = .system(.medium)
        t.numeralTracking = -0.03
        t.veil = d ? b(0.36) : w(0.18)
        t.chart = .bars
        t.lightText = d
    }

    /// Paper and ink: no glow, no blur, only the numbers move.
    private static func ink(_ t: inout Theme) {
        let d = t.dark
        let paper = Color(hex: d ? 0x1C1C1B : 0xF5F3EF)
        t.surface = .solid([paper])
        t.fg = Color(hex: d ? 0xE9E6E0 : 0x1C1C1A); t.muted = Color(hex: d ? 0x9C988F : 0x6B6760); t.dim = Color(hex: d ? 0x6C6962 : 0xA29D94)
        t.focus = t.fg; t.brk = Color(hex: d ? 0x8FA6B8 : 0x55697A)
        t.track = Color(hex: d ? 0x363531 : 0xDDD8CF)
        t.tile = .clear; t.blob = 0
        t.rim = Color(hex: d ? 0x34332F : 0xD8D3CA); t.rim2 = Color(hex: d ? 0x2C2B28 : 0xE2DED6)
        t.well = .clear; t.glass = .clear
        t.buttonTop = t.fg; t.buttonBottom = t.fg; t.buttonFg = paper
        t.row = t.fg; t.rowFg = paper
        t.glow = 0; t.shadow = d ? 0.5 : 0.1
        t.radius = 10; t.tileRadius = 6; t.buttonRadius = 6
        t.numerals = .mono(.regular); t.numeralTracking = -0.05
        t.veil = paper.opacity(d ? 0.75 : 0.7)
        t.chart = .bars; t.lightText = d
    }

    /// True black, one quiet amber, thin numerals. Always dark.
    private static func midnight(_ t: inout Theme) {
        t.surface = .solid([.black])
        t.fg = w(0.8); t.muted = w(0.42); t.dim = w(0.3)
        t.focus = Color(hex: 0xE8A04C); t.brk = Color(hex: 0x6B9BD1)
        t.track = w(0.08); t.tile = Color(hex: 0x0B0B0C); t.blob = 0
        t.rim = w(0.1); t.rim2 = w(0.08)
        t.well = Color(hex: 0x0A0A0B); t.glass = w(0.05)
        t.buttonTop = w(0.1); t.buttonBottom = w(0.1); t.buttonFg = w(0.88)
        t.row = w(0.08)
        t.glow = 0.1; t.shadow = 0.6
        t.radius = 28; t.tileRadius = 16
        t.numerals = .system(.ultraLight); t.numeralTracking = -0.02
        t.veil = b(0.85)
        t.chart = .dots; t.lightText = true
    }

    /// Moss and mist glass.
    private static func forest(_ t: inout Theme) {
        let d = t.dark
        t.surface = .glass(tint: Color(hex: d ? 0x0F2218 : 0xDCEBD6), opacity: d ? 0.66 : 0.6, sheen: d ? 0.06 : 0.25)
        t.fg = Color(hex: d ? 0xE3EFE0 : 0x1D3223); t.muted = Color(hex: d ? 0x9FBAA6 : 0x52705D); t.dim = Color(hex: d ? 0x6E8A77 : 0x8AA394)
        t.focus = Color(hex: d ? 0x7CC58F : 0x3B8A55); t.brk = Color(hex: d ? 0x8CC4D4 : 0x4F95AA)
        t.track = d ? Color(hex: 0xB4E6BE, 0.12) : Color(hex: 0x285032, 0.15)
        t.tile = d ? w(0.06) : w(0.35); t.tileA = Color(hex: d ? 0x3E8A55 : 0x8CC084); t.tileB = Color(hex: d ? 0x4F95AA : 0xB8D6C9); t.blob = 0.55
        t.rim = d ? Color(hex: 0xB4E6BE, 0.22) : w(0.7); t.rim2 = d ? Color(hex: 0xB4E6BE, 0.12) : Color(hex: 0x285032, 0.14)
        t.highlight = d ? Color(hex: 0xC8FFD2, 0.1) : w(0.8)
        t.well = d ? b(0.2) : w(0.3); t.glass = d ? w(0.08) : w(0.4)
        if d { t.buttonTop = Color(hex: 0xCDEBD2); t.buttonBottom = Color(hex: 0xA5D3B0); t.buttonFg = Color(hex: 0x10241A) }
        else { t.buttonTop = Color(hex: 0x2C5C3B); t.buttonBottom = Color(hex: 0x2C5C3B); t.buttonFg = Color(hex: 0xEEF6EA) }
        t.row = d ? w(0.1) : w(0.5)
        t.glow = d ? 0.25 : 0.2; t.shadow = d ? 0.5 : 0.22
        t.radius = 32; t.tileRadius = 20
        t.numerals = .custom("Charter-Roman"); t.numeralTracking = -0.03
        t.veil = d ? Color(hex: 0x0F2218, 0.45) : Color(hex: 0xDCEBD6, 0.3)
        t.chart = .dots; t.lightText = d
    }

    /// Frosted porcelain: milky raised pills with glossy double rims, pastel glass orbs, a silver
    /// primary button and deep navy type. Dark is the same pieces in graphite.
    private static func porcelain(_ t: inout Theme) {
        let d = t.dark
        t.porcelain = true
        t.surface = .solid(d ? [Color(hex: 0x2A3039), Color(hex: 0x1C2027)] : [Color(hex: 0xFCFDFE), Color(hex: 0xEDF1F5)])
        t.fg = Color(hex: d ? 0xE9EEF4 : 0x1B2B45)
        t.muted = Color(hex: d ? 0x8E99A7 : 0x838C97)
        t.dim = Color(hex: d ? 0x65707E : 0xA3ADB9)
        t.focus = Color(hex: d ? 0xF6AA78 : 0xEE8E54)
        t.brk = Color(hex: d ? 0x72CBE4 : 0x45AFCF)
        t.control = Color(hex: d ? 0xB7A6F6 : 0x9581E6)
        t.track = Color(hex: d ? 0x363D47 : 0xDCE3EA)
        t.metal = Color(hex: d ? 0x6D7886 : 0xB4C0CC)
        t.tile = Color(hex: d ? 0x2B313A : 0xF7F9FB); t.blob = 0
        t.rim = d ? w(0.13) : w(0.95); t.rim2 = d ? Color(hex: 0x3A414B) : Color(hex: 0xD6DEE6)
        t.highlight = d ? w(0.24) : .white
        t.well = Color(hex: d ? 0x1E232A : 0xE9EEF2)
        t.glass = Color(hex: d ? 0x2E343D : 0xF3F6F9)
        t.raisedTop = Color(hex: d ? 0x353C46 : 0xFDFEFE)
        t.raisedBottom = Color(hex: d ? 0x272C34 : 0xEDF1F5)
        t.buttonTop = Color(hex: d ? 0x56606C : 0xF2F5F8)
        t.buttonBottom = Color(hex: d ? 0x2E353E : 0xC7D1DA)
        t.buttonFg = Color(hex: d ? 0xF3F6FA : 0x1B2B45)
        t.row = Color(hex: d ? 0x3C444F : 0xFFFFFF); t.rowFg = t.fg
        t.glow = 0; t.shadow = d ? 0.55 : 0.14
        t.radius = 44; t.tileRadius = 24
        t.numerals = .system(.medium); t.numeralTracking = -0.035
        t.veil = d ? Color(hex: 0x111418, 0.55) : Color(hex: 0xE3E8EC, 0.55)
        t.chart = .bars; t.lightText = d
    }

    /// Solid colour, thick edges, heavy type. No transparency.
    private static func highContrast(_ t: inout Theme) {
        let d = t.dark
        let ground: Color = d ? .black : .white
        t.surface = .solid([ground])
        t.fg = d ? .white : .black; t.muted = Color(hex: d ? 0xE6E6E6 : 0x1F1F1F); t.dim = Color(hex: d ? 0xA8A8A8 : 0x555555)
        t.focus = Color(hex: d ? 0xFF6B6B : 0xC00000); t.brk = Color(hex: d ? 0x7FB2FF : 0x0038B8)
        t.track = Color(hex: d ? 0x444444 : 0xD0D0D0)
        t.tile = ground; t.blob = 0
        t.rim = t.fg; t.rimWidth = 2; t.rim2 = t.fg
        t.well = ground; t.glass = ground
        t.buttonTop = t.fg; t.buttonBottom = t.fg; t.buttonFg = ground
        t.row = t.fg; t.rowFg = ground
        t.glow = 0; t.shadow = 0
        t.radius = 14; t.tileRadius = 8; t.buttonRadius = 8
        t.numerals = .system(.bold); t.numeralTracking = -0.02
        t.veil = ground.opacity(0.8)
        t.chart = .bars; t.lightText = d
    }
}

extension Color {
    init(hex: UInt32, _ opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

// MARK: - Which theme is in use

/// The theme choice, shared by every window. AppModel keeps it in step with the settings.
@MainActor
final class LookStore: ObservableObject {
    static let shared = LookStore()
    @Published private(set) var theme: ThemeID = .aurora
    @Published private(set) var appearance: AppearanceChoice = .system
    @Published private(set) var timer: TimerStyle?
    @Published private(set) var clockFont: ClockFont?
    /// System Settings → Accessibility → Display → Increase contrast.
    @Published private(set) var increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    private var contrastObserver: NSObjectProtocol?

    init() {
        contrastObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                let on = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
                if self?.increaseContrast != on { self?.increaseContrast = on }
            }
        }
    }

    /// The theme drawn on screen. With Increase Contrast on, themes switch to High Contrast while
    /// preserving the saved theme choice for when the setting is turned back off.
    var effectiveTheme: ThemeID {
        increaseContrast ? .highContrast : theme
    }
    /// The timer style keeps following the chosen theme, not the contrast stand-in.
    var effectiveTimer: TimerStyle { timer ?? theme.defaultTimer }

    func update(from s: EkagraSettings) {
        if theme != s.theme { theme = s.theme }
        if appearance != s.appearance { appearance = s.appearance }
        if timer != s.timerStyle { timer = s.timerStyle }
        if clockFont != s.clockFont { clockFont = s.clockFont }
    }

    /// The resolved mode, for AppKit code outside SwiftUI (window chrome, the break screen's blur).
    var isDark: Bool {
        let system = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return appearance.isDark(systemDark: system, theme: effectiveTheme)
    }

    var current: Theme { Theme.make(effectiveTheme, dark: isDark, timer: effectiveTimer, clockFont: clockFont) }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.make(.aurora, dark: true, timer: nil)
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Wrap every hosted root in this: it resolves the theme for the current appearance and
/// gives system controls (text fields, pickers) the matching light or dark look.
struct ThemeRoot<Content: View>: View {
    @ObservedObject private var look = LookStore.shared
    @Environment(\.colorScheme) private var system
    @ViewBuilder var content: Content

    var body: some View {
        let dark = look.appearance.isDark(systemDark: system == .dark, theme: look.effectiveTheme)
        let t = Theme.make(look.effectiveTheme, dark: dark, timer: look.effectiveTimer)
        content
            .environment(\.theme, t)
            .environment(\.colorScheme, t.scheme)
            .tint(t.controlColor)
    }
}
