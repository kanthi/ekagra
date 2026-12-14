import AppKit
import EkagraCore
import SwiftUI

/// Single unified Aura theme (Prism Bento Liquid Glass) resolved for Light, Dark, or Increase Contrast.
struct Theme: Equatable {
    var id: ThemeID = .aura
    var dark = false
    var highContrast = false
    var timer: TimerStyle = .halo
    var timerFont: TimerFont = .dotMatrix

    // Typography & inks
    var fg = Color(hex: 0x151821)
    var muted = Color(hex: 0x1C202A, 0.68)
    var dim = Color(hex: 0x1C202A, 0.38)
    var numeralsFontWeight: Font.Weight = .medium
    var numeralTracking: CGFloat = -0.04

    // Pleasant pastel tomato red (Focus) & pastel green (Break)
    var focus = Color(hex: 0xE87461)
    var focusHi = Color(hex: 0xF59E8E)
    var focusMist = Color(hex: 0xFBBFB3)

    var brk = Color(hex: 0x4EB987)
    var brkHi = Color(hex: 0x82DBB2)
    var brkMist = Color(hex: 0xB4EED3)

    // High-contrast label colors for translucent pastel glass-glow buttons
    var ctaInkFocus = Color(hex: 0x2A0F0C)
    var ctaInkBreak = Color(hex: 0x0B281B)

    // Shell, bento, lens & track surfaces
    var shellTop = Color(hex: 0xFCFBF9, 0.58)
    var shellBottom = Color(hex: 0xF2F5F3, 0.48)
    var bentoBg = Color.white.opacity(0.32)
    var wellBg = Color.white.opacity(0.30)
    var track = Color(hex: 0x161A24, 0.10)
    var divider = Color(hex: 0x161A24, 0.08)

    // Iridescent Prism Bento washes (Focus & Break)
    var prismFocusA = Color(hex: 0xF8B2A2, 0.42)
    var prismFocusB = Color(hex: 0xF5C6AA, 0.36)
    var prismFocusC = Color(hex: 0x8EE0BA, 0.38)
    var prismBreakA = Color(hex: 0x84E0B6, 0.44)
    var prismBreakB = Color(hex: 0xA8ECCE, 0.36)
    var prismBreakC = Color(hex: 0xF5C2AE, 0.28)

    // Optical glass rims & lens spheres
    var rim = Color.white.opacity(0.86)
    var rim2 = Color.white.opacity(0.72)
    var rimWidth: CGFloat = 1
    var highlight = Color.white.opacity(0.92)
    var lensTop = Color.white.opacity(0.54)
    var lensMid = Color.white.opacity(0.18)
    var lensBottom = Color(hex: 0xDCE2E8, 0.26)

    // Depth, shadows & full-screen break backdrop veil
    var shadow: Double = 0.16
    var glow: Double = 0.28
    var veil = Color(hex: 0xDCE6DF, 0.22)
    var numeralShadow: Color?

    var radius: CGFloat = 32
    var tileRadius: CGFloat = 20
    var buttonRadius: CGFloat = 999
    var lightText = false

    var scheme: ColorScheme { lightText ? .dark : .light }
    var controlColor: Color { focus }
    func accent(_ isBreak: Bool) -> Color { isBreak ? brk : focus }
    func accentHi(_ isBreak: Bool) -> Color { isBreak ? brkHi : focusHi }
    func accentMist(_ isBreak: Bool) -> Color { isBreak ? brkMist : focusMist }
    func ctaInk(for accent: Color) -> Color {
        if !lightText {
            return accent == brk ? ctaInkBreak : ctaInkFocus
        }
        return .white
    }

    func num(_ size: CGFloat) -> Font {
        switch timerFont {
        case .rounded:
            return .system(size: size, weight: .medium, design: .rounded)
        case .ultraLight:
            return .system(size: size, weight: .ultraLight, design: .default)
        case .mono:
            return .system(size: size, weight: .light, design: .monospaced)
        case .serif:
            return .system(size: size, weight: .regular, design: .serif)
        case .dotMatrix, .hairline:
            return .system(size: size, weight: numeralsFontWeight, design: .monospaced)
        }
    }

    var effectiveNumeralTracking: CGFloat {
        switch timerFont {
        case .rounded: return -0.03
        case .ultraLight: return -0.055
        case .mono: return -0.04
        case .serif: return -0.025
        case .dotMatrix, .hairline: return numeralTracking
        }
    }

    private static let cachedLight = build(dark: false, highContrast: false)
    private static let cachedDark = build(dark: true, highContrast: false)
    private static let cachedLightHC = build(dark: false, highContrast: true)
    private static let cachedDarkHC = build(dark: true, highContrast: true)

    static func make(dark: Bool, highContrast: Bool = false, timerFont: TimerFont = .dotMatrix) -> Theme {
        var base: Theme
        switch (dark, highContrast) {
        case (false, false): base = cachedLight
        case (true, false): base = cachedDark
        case (false, true): base = cachedLightHC
        case (true, true): base = cachedDarkHC
        }
        base.timerFont = timerFont
        return base
    }

    private static func build(dark: Bool, highContrast: Bool) -> Theme {
        var t = Theme()
        t.dark = dark
        t.highContrast = highContrast

        if highContrast {
            let ground: Color = dark ? .black : .white
            t.fg = dark ? .white : .black
            t.muted = Color(hex: dark ? 0xE2E6EC : 0x22262E)
            t.dim = Color(hex: dark ? 0xA8B0BC : 0x565D68)
            t.focus = Color(hex: dark ? 0xFF8B78 : 0xB82D1F)
            t.focusHi = Color(hex: dark ? 0xFFB0A3 : 0xD64535)
            t.focusMist = Color(hex: dark ? 0xFFD0C8 : 0xF5B5AC)
            t.brk = Color(hex: dark ? 0x6CE0A9 : 0x146E45)
            t.brkHi = Color(hex: dark ? 0x9AF0C7 : 0x238E5C)
            t.brkMist = Color(hex: dark ? 0xC4F7DF : 0xA8DFC6)
            t.ctaInkFocus = dark ? .white : Color(hex: 0x2A0F0C)
            t.ctaInkBreak = dark ? .white : Color(hex: 0x0B281B)
            t.shellTop = ground
            t.shellBottom = ground
            t.bentoBg = ground
            t.wellBg = ground
            t.track = Color(hex: dark ? 0x3A3F47 : 0xD2D6DC)
            t.divider = t.fg.opacity(0.45)
            t.prismFocusA = t.focus.opacity(0.14); t.prismFocusB = .clear; t.prismFocusC = .clear
            t.prismBreakA = t.brk.opacity(0.14); t.prismBreakB = .clear; t.prismBreakC = .clear
            t.rim = t.fg; t.rim2 = t.fg.opacity(0.85); t.rimWidth = 2; t.highlight = t.fg
            t.lensTop = ground; t.lensMid = ground; t.lensBottom = ground
            t.shadow = 0; t.glow = 0
            t.veil = ground.opacity(0.82)
            t.lightText = dark
            return t
        }

        if dark {
            t.fg = Color(hex: 0xF3F6FA)
            t.muted = Color(hex: 0xDAE2EC, 0.72)
            t.dim = Color(hex: 0xDAE2EC, 0.40)
            t.focus = Color(hex: 0xE87461)
            t.focusHi = Color(hex: 0xF59E8E)
            t.focusMist = Color(hex: 0xFBBFB3)
            t.brk = Color(hex: 0x4EB987)
            t.brkHi = Color(hex: 0x82DBB2)
            t.brkMist = Color(hex: 0xB4EED3)
            t.ctaInkFocus = .white
            t.ctaInkBreak = .white

            t.shellTop = Color(hex: 0x161A20, 0.78)
            t.shellBottom = Color(hex: 0x0D1015, 0.74)
            t.bentoBg = Color.white.opacity(0.055)
            t.wellBg = Color.white.opacity(0.05)
            t.track = Color.white.opacity(0.12)
            t.divider = Color.white.opacity(0.09)

            t.prismFocusA = Color(hex: 0xE87461, 0.20)
            t.prismFocusB = Color(hex: 0xF5A88C, 0.14)
            t.prismFocusC = Color(hex: 0x4EB987, 0.18)
            t.prismBreakA = Color(hex: 0x4EB987, 0.24)
            t.prismBreakB = Color(hex: 0x82DBB2, 0.18)
            t.prismBreakC = Color(hex: 0xE87461, 0.12)

            t.rim = Color.white.opacity(0.18)
            t.rim2 = Color.white.opacity(0.14)
            t.highlight = Color.white.opacity(0.24)
            t.lensTop = Color.white.opacity(0.17)
            t.lensMid = Color.white.opacity(0.05)
            t.lensBottom = Color.white.opacity(0.09)

            t.shadow = 0.56
            t.glow = 0.32
            t.veil = Color(hex: 0x080C0F, 0.36)
            t.numeralShadow = nil
            t.lightText = true
        } else {
            t.fg = Color(hex: 0x151821)
            t.muted = Color(hex: 0x1C202A, 0.68)
            t.dim = Color(hex: 0x1C202A, 0.38)
            t.focus = Color(hex: 0xE87461)
            t.focusHi = Color(hex: 0xF59E8E)
            t.focusMist = Color(hex: 0xFBBFB3)
            t.brk = Color(hex: 0x4EB987)
            t.brkHi = Color(hex: 0x82DBB2)
            t.brkMist = Color(hex: 0xB4EED3)
            t.ctaInkFocus = Color(hex: 0x2A0F0C)
            t.ctaInkBreak = Color(hex: 0x0B281B)

            t.shellTop = Color(hex: 0xFCFBF9, 0.58)
            t.shellBottom = Color(hex: 0xF2F5F3, 0.48)
            t.bentoBg = Color.white.opacity(0.32)
            t.wellBg = Color.white.opacity(0.30)
            t.track = Color(hex: 0x161A24, 0.10)
            t.divider = Color(hex: 0x161A24, 0.08)

            t.prismFocusA = Color(hex: 0xF8B2A2, 0.42)
            t.prismFocusB = Color(hex: 0xF5C6AA, 0.36)
            t.prismFocusC = Color(hex: 0x8EE0BA, 0.38)
            t.prismBreakA = Color(hex: 0x84E0B6, 0.44)
            t.prismBreakB = Color(hex: 0xA8ECCE, 0.36)
            t.prismBreakC = Color(hex: 0xF5C2AE, 0.28)

            t.rim = Color.white.opacity(0.86)
            t.rim2 = Color.white.opacity(0.74)
            t.highlight = Color.white.opacity(0.94)
            t.lensTop = Color.white.opacity(0.54)
            t.lensMid = Color.white.opacity(0.18)
            t.lensBottom = Color(hex: 0xDCE2E8, 0.26)

            t.shadow = 0.16
            t.glow = 0.26
            t.veil = Color(hex: 0xDCE6DF, 0.22)
            t.numeralShadow = Color.white.opacity(0.35)
            t.lightText = false
        }
        return t
    }

    static func make(_ id: ThemeID, dark: Bool, timer: TimerStyle?) -> Theme {
        make(dark: dark, highContrast: false)
    }
}

extension Color {
    init(hex: UInt32, _ opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

// MARK: - Appearance state shared across every window

@MainActor
final class LookStore: ObservableObject {
    static let shared = LookStore()
    @Published private(set) var appearance: AppearanceChoice = .system
    @Published private(set) var timerFont: TimerFont = .dotMatrix
    /// System Settings -> Accessibility -> Display -> Increase contrast.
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

    func update(from s: EkagraSettings) {
        if appearance != s.appearance { appearance = s.appearance }
        if timerFont != s.timerFont { timerFont = s.timerFont }
    }

    /// Resolved light/dark mode for AppKit chrome (window appearance, break overlay blur).
    var isDark: Bool {
        let system = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return appearance.isDark(systemDark: system)
    }

    var current: Theme { Theme.make(dark: isDark, highContrast: increaseContrast, timerFont: timerFont) }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.make(dark: false)
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Resolves the single Aura theme against the user's System / Light / Dark appearance choice.
struct ThemeRoot<Content: View>: View {
    @ObservedObject private var look = LookStore.shared
    @Environment(\.colorScheme) private var system
    @ViewBuilder var content: Content

    var body: some View {
        let dark = look.appearance.isDark(systemDark: system == .dark)
        let t = Theme.make(dark: dark, highContrast: look.increaseContrast, timerFont: look.timerFont)
        content
            .environment(\.theme, t)
            .environment(\.colorScheme, t.scheme)
            .tint(t.controlColor)
    }
}
