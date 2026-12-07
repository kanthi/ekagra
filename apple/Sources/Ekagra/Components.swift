import AppKit
import EkagraCore
import SwiftUI

// Building blocks every surface uses. They take all colours, radii and fonts from the theme
// in the environment (see Theme.swift), so switching theme restyles everything at once.

// MARK: - Card

extension View {
    /// The theme's slab: glass, solid or system glass. `glow` lights it from inside.
    func themeCard(glow: Color, radius: CGFloat = 38, glowY: CGFloat = 0.58, shadow: Bool = true) -> some View {
        modifier(ThemeCard(glow: glow, radius: radius, glowY: glowY, shadow: shadow))
    }
}

struct ThemeCard: ViewModifier {
    var glow: Color
    var radius: CGFloat
    var glowY: CGFloat
    var shadow: Bool
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.porcelainBackdrop) private var windowBlur

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(radius, t.radius), style: .continuous)
        if t.porcelain {
            content.porcelainCard(shape, t, shadow: shadow)
        } else if t.studioGlass {
            content
                .background { StudioGlassBackdrop(shape: shape, glow: glow, glowY: glowY, windowBlur: windowBlur && !reduce) }
                .overlay(StudioGlassRim(shape: shape, dark: t.dark))
                .shadow(color: .black.opacity(shadow ? t.shadow : 0), radius: 22, y: 12)
        } else {
            styled(content, shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [t.highlight == .clear ? t.rim : t.highlight, t.rim, t.rim],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: t.rimWidth))
                .shadow(color: .black.opacity(shadow ? t.shadow : 0), radius: 18, y: 10)
        }
    }

    private var useSystemGlass: Bool {
        if case .system = t.surface { return !reduce && windowBlur }
        return false
    }

    @ViewBuilder private func styled(_ content: Content, _ shape: RoundedRectangle) -> some View {
        if useSystemGlass {
            if #available(macOS 26.0, *) {
                content.glassEffect(.regular, in: shape)
            } else {
                content.background { ZStack { BehindWindowBlur(dark: t.dark, material: .popover); glowLayer }.clipShape(shape) }
            }
        } else {
            content.background { ZStack { base; glowLayer }.clipShape(shape) }
        }
    }

    @ViewBuilder private var base: some View {
        switch t.surface {
        case .glass(let tint, let opacity, let sheen):
            if reduce {
                tint
            } else {
                if windowBlur { BehindWindowBlur(dark: t.dark) }
                tint.opacity(opacity)
                LinearGradient(colors: [.white.opacity(sheen), .white.opacity(sheen * 0.3), .white.opacity(sheen * 0.65)],
                               startPoint: .top, endPoint: .bottom)
            }
        case .solid(let colors):
            LinearGradient(colors: colors.count > 1 ? colors : [colors.first ?? .black, colors.first ?? .black],
                           startPoint: .top, endPoint: .bottom)
        case .system:
            if reduce {
                t.dark ? Color(hex: 0x2A2A2E) : Color(hex: 0xF2F2F4)
            } else {
                // Off-screen snapshot fallback when no live window compositor is behind the view.
                (t.dark ? Color(hex: 0x1E2128).opacity(0.62) : Color.white.opacity(0.62))
                LinearGradient(colors: [.white.opacity(t.dark ? 0.12 : 0.42), .white.opacity(0.04), .white.opacity(t.dark ? 0.06 : 0.22)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    @ViewBuilder private var glowLayer: some View {
        if t.glow > 0 {
            EllipticalGradient(colors: [glow.opacity(t.glow), .clear], center: UnitPoint(x: 0.5, y: glowY),
                               startRadiusFraction: 0, endRadiusFraction: 0.42)
        }
    }
}

/// The desktop, blurred, behind a window or panel.
struct BehindWindowBlur: NSViewRepresentable {
    var dark: Bool
    var material: NSVisualEffectView.Material?
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.state = .active
        updateNSView(v, context: context)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material ?? (dark ? .hudWindow : .fullScreenUI)
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
}

// MARK: - Numbers

extension View {
    /// The theme's treatment of big numbers: a soft shadow on bright glass.
    func themeNumerals(_ accent: Color) -> some View { modifier(Numerals(accent: accent)) }
}

private struct Numerals: ViewModifier {
    var accent: Color
    @Environment(\.theme) private var t
    func body(content: Content) -> some View {
        content
            .shadow(color: t.numeralShadow ?? .clear, radius: 7, y: 1)
    }
}

/// Redraws its content on every clock tick. Only the parts of a view that show the time go inside one,
/// so the rest of the window isn't rebuilt every second.
struct Ticking<Content: View>: View {
    @ObservedObject var clock: AppModel.Clock
    @ViewBuilder var content: () -> Content
    var body: some View { content() }
}

/// Minutes and seconds in the theme's numeral face, seconds dimmed, with smooth numeric-roll ticks.
struct ClockText: View {
    var seconds: TimeInterval
    var size: CGFloat
    var accent: Color
    var suffix: String?
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wholeSeconds: Int { max(0, Int(seconds.rounded(.up))) }

    var body: some View {
        let italicSeconds = t.clockFont == .serif
        var text = Num.clock(seconds, dim: t.dim, italicSeconds: italicSeconds)
        if let suffix { text = text + Text(suffix).font(.system(size: size * 0.45)).foregroundColor(t.dim) }
        return text
            .font(t.num(size)).tracking(size * t.numeralTracking).monospacedDigit()
            .foregroundStyle(t.fg).lineLimit(1)
            .themeNumerals(accent)
            .contentTransition(.numericText(countsDown: true))
            .animation(reduceMotion ? nil : .snappy(duration: 0.24, extraBounce: 0), value: wholeSeconds)
    }
}

enum Num {
    /// "18" bright, ":42" dim.
    static func clock(_ seconds: TimeInterval, dim: Color, italicSeconds: Bool = false) -> Text {
        let c = HistoryMath.clock(seconds)
        let parts = c.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return Text(c) }
        let sec = Text(":" + parts[1]).foregroundColor(dim)
        return Text(parts[0]) + (italicSeconds ? sec.italic() : sec)
    }

    /// "1h 40m" with the units dim, or "25 min".
    static func duration(minutes: Int, dim: Color) -> Text {
        if minutes >= 60 {
            return Text("\(minutes / 60)") + Text("h ").foregroundColor(dim)
                + Text(String(format: "%02d", minutes % 60)) + Text("m").foregroundColor(dim)
        }
        return Text("\(minutes)") + Text(" min").foregroundColor(dim)
    }

    static func value(_ v: String, unit: String, dim: Color) -> Text {
        Text(v) + Text(unit).foregroundColor(dim)
    }
}

// MARK: - Tiles

/// A tile lit by the theme's coloured light (none on the plain themes). `cool` uses the break colour.
struct FrostTile<Content: View>: View {
    var flip = false
    var cool = false
    var compact = false
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.tileRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, compact ? 13 : 14)
            .padding(.top, compact ? 10 : 13)
            .padding(.bottom, compact ? 10 : 12)
            .frame(maxWidth: .infinity, minHeight: compact ? 84 : 108, maxHeight: compact ? 94 : 118, alignment: .topLeading)
            .background {
                if t.porcelain {
                    Color.clear.porcelainRaised(shape, t)
                } else if t.studioGlass {
                    StudioGlassSurface(shape: shape, highlighted: false, tint: t.tile)
                } else {
                ZStack {
                    t.tile
                    if t.blob > 0 {
                        blob(cool ? t.brk : t.tileA, x: flip ? 0.75 : 0.3, y: 0.3)
                        blob(cool ? t.tileA : t.tileB, x: flip ? 0.25 : 0.75, y: 0.82)
                        if t.tileC != .clear { blob(t.tileC, x: flip ? 0.7 : 0.4, y: 0.72) }
                    }
                }
                .clipShape(shape)
                }
            }
            .overlay(shape.strokeBorder(t.porcelain || t.studioGlass ? .clear : t.rim2, lineWidth: t.id == .highContrast ? 2 : 1))
            .foregroundStyle(t.fg)
    }

    private func blob(_ c: Color, x: CGFloat, y: CGFloat) -> some View {
        EllipticalGradient(colors: [c.opacity(t.blob), .clear], center: UnitPoint(x: x, y: y),
                           startRadiusFraction: 0, endRadiusFraction: 0.62)
    }
}

/// Label at the top of a tile, value pinned to the bottom.
struct TileText: View {
    var key: String
    var value: Text
    var note: String?
    var compact = false
    @Environment(\.theme) private var t
    var body: some View {
        Text(key).font(.system(size: compact ? 12 : 13)).foregroundStyle(t.muted)
        Spacer(minLength: compact ? 6 : 10)
        value.font(t.num(compact ? 25 : 30)).tracking(compact ? -0.6 : -1).monospacedDigit().foregroundStyle(t.fg)
            .lineLimit(1).minimumScaleFactor(0.6)
        if let note { Text(note).font(.system(size: compact ? 11.5 : 12)).foregroundStyle(t.muted).padding(.top, compact ? 2 : 3).lineLimit(1) }
    }
}

// MARK: - Pill

struct Pill: View {
    var text: String
    var dot: Color?
    /// Positive shows a green ▲, negative a red ▼.
    var trend: Int?
    @Environment(\.theme) private var t

    var body: some View {
        let row = HStack(spacing: 8) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7).shadow(color: t.glow > 0 ? dot : .clear, radius: 4) }
            if let trend {
                Triangle().fill(trend >= 0 ? Color(hex: 0x35D07F) : t.focus)
                    .frame(width: 10, height: 7).rotationEffect(.degrees(trend >= 0 ? 0 : 180))
            }
            Text(text).font(.system(size: 13, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        if t.porcelain {
            row.foregroundStyle(t.fg)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .porcelainRaised(Capsule(), t, size: 30)
        } else if t.studioGlass {
            row.foregroundStyle(t.fg)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(StudioGlassSurface(shape: Capsule(), highlighted: false, tint: t.glass))
        } else {
            row.foregroundStyle(t.fg.opacity(0.92))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(t.glass, in: Capsule())
                .overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() }
    }
}

// MARK: - Buttons

struct ThemeButtonStyle: ButtonStyle {
    enum Kind { case primary(Color), glass, orbGlass(Color), chargeKey(Color) }
    var kind: Kind
    var height: CGFloat = 44
    var fill = true
    var iconOnly = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.theme) private var t

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        let h = height
        let shape = RoundedRectangle(cornerRadius: min(t.buttonRadius, h / 2), style: .continuous)
        let isCharge: Bool = if case .chargeKey = kind { true } else { false }
        let primary: Bool = if case .primary = kind { true } else { false }
        let glow: Color = switch kind {
        case .primary(let c), .chargeKey(let c): c
        default: .clear
        }
        let orbTint: Color? = if case .orbGlass(let c) = kind { c } else { nil }

        if isCharge && t.lightText && t.id != .highContrast && t.id != .ink {
            chargeKeyBody(configuration, h: h, shape: shape, accent: glow)
        } else if t.porcelain {
            porcelain(configuration, h: h, primary: primary || isCharge, orbTint: orbTint)
        } else {
            let effectivePrimary = primary || isCharge
            configuration.label
                .font(.system(size: h < 40 ? 12.5 : 15, weight: t.id == .highContrast ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, iconOnly ? 0 : (h < 40 ? 12 : 14))
                .frame(maxWidth: fill ? .infinity : nil)
                .frame(width: iconOnly ? h + 8 : nil, height: h)
                .foregroundStyle(effectivePrimary ? t.buttonFg : t.fg)
                .background {
                    if t.studioGlass {
                        if effectivePrimary {
                            shape.fill(LinearGradient(colors: [t.buttonTop, t.buttonBottom], startPoint: .top, endPoint: .bottom))
                        } else {
                            // SOURCE BTN V.04 optical refractive concave glass bubble
                            OpticalRefractiveButtonFace(shape: shape, pressed: configuration.isPressed,
                                                        tint: orbTint.map { $0.opacity(t.dark ? 0.14 : 0.12) } ?? t.glass)
                        }
                    } else if effectivePrimary {
                        shape.fill(LinearGradient(colors: [t.buttonTop, t.buttonBottom], startPoint: .top, endPoint: .bottom))
                    } else {
                        shape.fill(t.glass)
                        if configuration.isPressed { shape.fill(t.row) }
                    }
                }
                .overlay {
                    if t.studioGlass {
                        if effectivePrimary {
                            StudioGlassRim(shape: shape, dark: false, strength: t.dark ? 0.55 : 0.35)
                        }
                    } else {
                        shape.strokeBorder(effectivePrimary ? Color.white.opacity(t.buttonGlow ? 0.6 : 0) : t.rim2,
                                           lineWidth: t.id == .highContrast && !effectivePrimary ? 2 : 1)
                    }
                }
                .shadow(color: (t.studioGlass && effectivePrimary ? Color.white : glow).opacity(effectivePrimary && t.buttonGlow ? (t.studioGlass ? 0.25 : 0.5) : 0),
                        radius: t.studioGlass ? 10 : 13)
                .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.45)
                .contentShape(shape)
        }
    }

    /// Halo Charge Key: smoked obsidian capsule with luminous cyan → violet → amber chromatic rim.
    @ViewBuilder private func chargeKeyBody(_ configuration: Configuration, h: CGFloat, shape: RoundedRectangle, accent: Color) -> some View {
        let spectrum = [Color(hex: 0x8EF4FF), Color(hex: 0xA58BFF), Color(hex: 0xFF9966), Color(hex: 0xFFE399)]
        configuration.label
            .font(.system(size: h < 40 ? 12.5 : 15, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, iconOnly ? 0 : 18)
            .frame(maxWidth: fill ? .infinity : nil)
            .frame(height: h)
            .foregroundStyle(Color(hex: 0xF5F8FD))
            .background {
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [Color(hex: 0x121E2E, 0.94), Color(hex: 0x1A1526, 0.94), Color(hex: 0x312018, 0.92)],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    shape.fill(
                        LinearGradient(colors: [.white.opacity(configuration.isPressed ? 0.14 : 0.08), .clear],
                                       startPoint: .top, endPoint: .bottom)
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: spectrum, startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5
                )
            )
            .shadow(color: accent.opacity(0.36), radius: 14, y: 2)
            .shadow(color: Color(hex: 0x8EF4FF, 0.22), radius: 10, x: -6)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(shape)
    }

    /// Porcelain: the silver capsule for the primary action, a pastel orb for icon-only buttons,
    /// a matching bezelled pastel capsule for `.orbGlass`, and a raised milky pill for text buttons.
    @ViewBuilder private func porcelain(_ configuration: Configuration, h: CGFloat, primary: Bool, orbTint: Color?) -> some View {
        let label = configuration.label.font(.system(size: h < 40 ? 12.5 : 15, weight: .medium)).lineLimit(1)
        Group {
            if primary {
                label.foregroundStyle(t.buttonFg)
                    .padding(.horizontal, iconOnly ? 0 : 22)
                    .frame(maxWidth: fill ? .infinity : nil).frame(width: iconOnly ? h + 8 : nil, height: h)
                    .background(PorcelainButtonFace(height: h, pressed: configuration.isPressed))
                    .contentShape(Capsule())
            } else if let tint = orbTint {
                PorcelainPillOrb(tint: tint, height: h, pressed: configuration.isPressed) { label }
                    .contentShape(Capsule())
            } else if iconOnly {
                Orb(tint: t.brk, size: h * 0.72, bezel: true) { label.font(.system(size: 14, weight: .light)) }
                    .scaleEffect(configuration.isPressed ? 0.96 : 1)
                    .contentShape(Circle())
            } else {
                label.foregroundStyle(t.fg)
                    .padding(.horizontal, h < 40 ? 12 : 14)
                    .frame(maxWidth: fill ? .infinity : nil).frame(height: h)
                    .porcelainRaised(Capsule(), t, lift: configuration.isPressed ? 0.3 : 0.8, size: h)
                    .shadow(color: t.dark ? .clear : Color(hex: 0x9CD4EE, 0.22), radius: 10, x: -4, y: 6)
                    .shadow(color: t.dark ? .clear : Color(hex: 0xD6B4EE, 0.20), radius: 10, x: 4, y: 6)
                    .contentShape(Capsule())
            }
        }
        .opacity(enabled ? 1 : 0.45)
    }
}

/// SOURCE BTN V.04 optical refractive glass surface: concave luminous bottom refraction + specular white rim.
struct OpticalRefractiveButtonFace<S: InsettableShape>: View {
    var shape: S
    var pressed: Bool
    var tint: Color
    @Environment(\.theme) private var t

    var body: some View {
        let d = t.dark
        ZStack {
            shape.fill(tint)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(d ? (pressed ? 0.26 : 0.20) : 0.62), location: 0.0),
                        .init(color: .white.opacity(d ? 0.04 : 0.14), location: 0.46),
                        .init(color: .white.opacity(d ? 0.16 : 0.48), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(d ? 0.72 : 0.96),
                             .white.opacity(d ? 0.18 : 0.45),
                             .white.opacity(d ? 0.62 : 0.90)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.15
            )
        )
    }
}

/// Tactile anodized obsidian hardware CTA with a live 5×5 LED dot-matrix Play/Pause keycap.
struct HardwareMatrixButton: View {
    var title: String
    var isRunning: Bool
    var accent: Color
    var action: () -> Void

    private static let pauseMatrix: [Int] = [
        0, 1, 0, 1, 0,
        0, 1, 0, 1, 0,
        0, 1, 0, 1, 0,
        0, 1, 0, 1, 0,
        0, 1, 0, 1, 0,
    ]
    private static let playMatrix: [Int] = [
        0, 1, 0, 0, 0,
        0, 1, 1, 0, 0,
        0, 1, 1, 1, 0,
        0, 1, 1, 0, 0,
        0, 1, 0, 0, 0,
    ]

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                LedKeycap(pattern: isRunning ? Self.pauseMatrix : Self.playMatrix, accent: accent)
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0xE6ECF5))
                    .frame(maxWidth: .infinity)
                    .padding(.trailing, 32)
            }
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
        }
        .buttonStyle(HardwareMatrixButtonStyle())
    }
}

private struct LedKeycap: View {
    var pattern: [Int]
    var accent: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Canvas { c, size in
            let cols = 5, rows = 5
            let dot: CGFloat = 2.8, gap: CGFloat = 2.6
            let totalW = CGFloat(cols) * dot + CGFloat(cols - 1) * gap
            let totalH = CGFloat(rows) * dot + CGFloat(rows - 1) * gap
            let x0 = (size.width - totalW) / 2
            let y0 = (size.height - totalH) / 2
            var litPath = Path(), dimPath = Path()
            for idx in 0..<25 {
                let r = idx / cols, col = idx % cols
                let rect = CGRect(x: x0 + CGFloat(col) * (dot + gap), y: y0 + CGFloat(r) * (dot + gap), width: dot, height: dot)
                let p = Path(roundedRect: rect, cornerRadius: 0.7)
                if pattern[idx] == 1 { litPath.addPath(p) } else { dimPath.addPath(p) }
            }
            c.fill(dimPath, with: .color(.white.opacity(0.14)))
            c.drawLayer { l in
                l.addFilter(.shadow(color: .white.opacity(0.85), radius: 3))
                l.fill(litPath, with: .color(.white))
            }
        }
        .frame(width: 36, height: 36)
        .background(
            shape.fill(LinearGradient(colors: [Color(hex: 0x2C303A), Color(hex: 0x1B1E25)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(0.45), radius: 4, y: 2)
    }
}

private struct HardwareMatrixButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [Color(hex: 0x1E222A), Color(hex: 0x13161C)], startPoint: .top, endPoint: .bottom))
                    if configuration.isPressed { shape.fill(.white.opacity(0.06)) }
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.08), .black.opacity(0.4)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            )
            .shadow(color: .black.opacity(0.48), radius: 10, y: 5)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .contentShape(shape)
    }
}

extension View {
    /// The theme's button, sized and styled consistently across every theme.
    func themedButton(_ kind: ThemeButtonStyle.Kind, height: CGFloat = 44, fill: Bool = true, iconOnly: Bool = false) -> some View {
        buttonStyle(ThemeButtonStyle(kind: kind, height: height, fill: fill, iconOnly: iconOnly))
    }
}

extension ButtonStyle where Self == ThemeButtonStyle {
    static func themed(_ kind: ThemeButtonStyle.Kind, height: CGFloat = 44, fill: Bool = true, iconOnly: Bool = false) -> ThemeButtonStyle {
        ThemeButtonStyle(kind: kind, height: height, fill: fill, iconOnly: iconOnly)
    }
}

// MARK: - Controls for Settings

/// A switch in the theme's colours: the track lights when on.
struct ThemeSwitch: ToggleStyle {
    @Environment(\.theme) private var t
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            Button { configuration.isOn.toggle() } label: {
                if t.porcelain {
                    // The reference's switch: a raised pill, and a glass bead a little taller than it
                    // that slides across; frosted with a green core when on.
                    let on = configuration.isOn
                    ZStack(alignment: on ? .trailing : .leading) {
                        Color.clear.porcelainRaised(Capsule(), t, size: 26).frame(width: 52, height: 26)
                            .frame(maxWidth: .infinity)
                        Orb(tint: on ? Color(hex: 0x6FD36A) : t.metal, size: 30, lit: on) { EmptyView() }
                    }
                    .frame(width: 60, height: 34)
                    .animation(.easeOut(duration: 0.15), value: on)
                } else if t.studioGlass {
                    let on = configuration.isOn
                    ZStack(alignment: on ? .trailing : .leading) {
                        StudioGlassSurface(shape: Capsule(), highlighted: on,
                                           tint: on ? t.controlColor.opacity(t.dark ? 0.52 : 0.68) : t.track)
                        Circle().fill(.white)
                            .frame(width: 20, height: 20)
                            .shadow(color: (on ? Color.white : Color.black).opacity(on ? 0.45 : 0.28), radius: on ? 4 : 2, y: on ? 0 : 1)
                            .padding(2.5)
                    }
                    .frame(width: 44, height: 26)
                    .animation(.easeOut(duration: 0.15), value: on)
                } else {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? t.controlColor.opacity(t.glow > 0 ? 0.75 : 1) : t.track)
                        .overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
                        .shadow(color: configuration.isOn && t.glow > 0 ? t.controlColor.opacity(0.5) : .clear, radius: 7)
                    Circle().fill(configuration.isOn && t.id == .highContrast ? t.selectedFg : .white)
                        .frame(width: 20, height: 20).shadow(color: .black.opacity(0.3), radius: 2, y: 1).padding(2)
                }
                .frame(width: 44, height: 26)
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("On"))
            .accessibilityValue(Text(configuration.isOn ? "on" : "off"))
        }
    }
}

/// A segmented chip row with smoked-glass lens highlight around the active option.
struct ChipPicker<T: Hashable>: View {
    @Binding var selection: T
    var options: [(T, String)]
    @Environment(\.theme) private var t
    var body: some View {
        HStack(spacing: 3) {
            ForEach(options.indices, id: \.self) { i in
                let (v, title) = options[i]
                let active = selection == v
                Button { selection = v } label: {
                    Text(title).font(.system(size: 12, weight: active ? .semibold : .medium))
                        .padding(.horizontal, 12).padding(.vertical, 5.5)
                        .foregroundStyle(active ? t.selectedFg : t.muted)
                        .background {
                            if active {
                                if t.porcelain {
                                    Color.clear.porcelainRaised(Capsule(), t, lift: 0.5)
                                } else if t.studioGlass {
                                    StudioGlassSurface(shape: Capsule(), highlighted: true, tint: t.row)
                                } else if t.id == .highContrast || t.id == .ink {
                                    Capsule().fill(t.row)
                                } else {
                                    // Smoked frosted glass lens highlight
                                    Capsule()
                                        .fill(LinearGradient(colors: [.white.opacity(t.dark ? 0.22 : 0.32), t.row],
                                                             startPoint: .top, endPoint: .bottom))
                                        .overlay(
                                            Capsule().strokeBorder(
                                                LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.1)],
                                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                                lineWidth: 1
                                            )
                                        )
                                        .shadow(color: .black.opacity(0.24), radius: 5, y: 2)
                                }
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3.5)
        .modifier(ChipTrack())
    }
}

private struct ChipTrack: ViewModifier {
    @Environment(\.theme) private var t
    func body(content: Content) -> some View {
        if t.porcelain {
            content.porcelainInset(Capsule(), t)
        } else if t.studioGlass {
            content.background(StudioGlassSurface(shape: Capsule(), highlighted: false, tint: t.well))
        } else {
            content.background(t.glass, in: Capsule()).overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
        }
    }
}

/// A slider drawn as dots, one per step. Click a dot to choose it. With keyboard focus (Tab, or
/// Full Keyboard Access) the arrow keys move it; VoiceOver can adjust it.
struct DotStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int
    var unit: String
    @Environment(\.theme) private var t

    private var count: Int { (range.upperBound - range.lowerBound) / step + 1 }
    private var index: Int { (value - range.lowerBound) / step }

    var body: some View {
        HStack(spacing: 0) {
            if t.porcelain { porcelainTrack } else {
            ForEach(0..<count, id: \.self) { i in
                let cur = i == index
                Circle().fill(cur ? t.controlColor : (i < index ? t.fg.opacity(0.85) : t.track))
                    .frame(width: cur ? 11 : 7, height: cur ? 11 : 7)
                    .shadow(color: cur && t.glow > 0 ? t.controlColor : .clear, radius: 5)
                    .frame(width: 13, height: 22)
                    .contentShape(Rectangle())
                    .onTapGesture { value = range.lowerBound + i * step }
            }
            }
            Num.value("\(value)", unit: " \(unit)", dim: t.dim)
                .font(.system(size: 14, weight: .medium)).monospacedDigit()
                .frame(minWidth: 66, alignment: .trailing)
        }
        .focusable()
        .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in value = max(range.lowerBound, value - step); return .handled }
        .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in value = min(range.upperBound, value + step); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            default: break
            }
        }
    }

    /// Porcelain: a fine groove with a pale fill and a glossy knob; click or drag to set.
    private var porcelainTrack: some View {
        let width = CGFloat(count) * 13, knobW: CGFloat = 16
        let frac = count > 1 ? CGFloat(index) / CGFloat(count - 1) : 0
        let x = knobW / 2 + (width - knobW) * frac
        return ZStack(alignment: .leading) {
            PorcelainRail(height: 6)
            Capsule().fill(LinearGradient(colors: [t.controlColor.opacity(0.12), t.controlColor.opacity(0.4)],
                                          startPoint: .leading, endPoint: .trailing))
                .frame(width: max(6, x), height: 6)
            PorcelainKnob(tint: t.controlColor).frame(width: knobW, height: 26).offset(x: x - knobW / 2)
        }
        .frame(width: width, height: 28)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            let f = min(1, max(0, (g.location.x - knobW / 2) / (width - knobW)))
            value = range.lowerBound + Int((f * CGFloat(count - 1)).rounded()) * step
        })
        .padding(.trailing, 8)
    }
}

/// Machined precision ruler slider (KOSMA-inspired): recessed channel, engraved hairline ticks,
/// giant debossed ghost value, and metallic slit thumb with haptic detents on drag.
struct KosmaSlider: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int
    var unit: String
    @Environment(\.theme) private var t

    private var stepsCount: Int { max(1, (range.upperBound - range.lowerBound) / step) }
    private var fraction: CGFloat {
        let clamped = min(range.upperBound, max(range.lowerBound, value))
        return CGFloat(clamped - range.lowerBound) / CGFloat(max(1, range.upperBound - range.lowerBound))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(t.fg)
                Spacer()
                Num.value("\(value)", unit: " \(unit)", dim: t.dim)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(t.fg)
            }

            GeometryReader { geo in
                let w = max(80, geo.size.width)
                let h: CGFloat = 38
                let thumbD: CGFloat = 30
                let pad: CGFloat = thumbD / 2 + 4
                let x = pad + (w - pad * 2) * fraction
                let trackShape = Capsule()

                ZStack(alignment: .leading) {
                    // Recessed machined channel
                    if t.porcelain {
                        Color.clear.porcelainInset(trackShape, t)
                    } else if t.id == .highContrast {
                        trackShape.fill(t.well).overlay(trackShape.strokeBorder(t.fg, lineWidth: 2))
                    } else {
                        trackShape
                            .fill(LinearGradient(
                                colors: t.lightText
                                    ? [Color(hex: 0x0D1420, 0.78), Color(hex: 0x172132, 0.65)]
                                    : [Color(hex: 0x0F172A, 0.12), Color(hex: 0x0F172A, 0.05)],
                                startPoint: .top, endPoint: .bottom
                            ))
                            .overlay(trackShape.strokeBorder(t.rim2, lineWidth: 1))
                    }

                    // Active shaded fill up to thumb
                    trackShape
                        .fill(LinearGradient(
                            colors: [t.controlColor.opacity(t.lightText ? 0.22 : 0.18), t.controlColor.opacity(t.lightText ? 0.10 : 0.06)],
                            startPoint: .leading, endPoint: .trailing
                        ))
                        .frame(width: max(h, x + thumbD / 2))
                        .clipShape(trackShape)

                    // Giant debossed ghost value typography inside channel
                    Text("\(value) \(unit)".uppercased())
                        .font(.system(size: 22, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(t.fg.opacity(t.lightText ? 0.10 : 0.09))
                        .padding(.leading, 16)
                        .allowsHitTesting(false)

                    // Engraved ruler ticks
                    Canvas { c, size in
                        let tickCount = 24
                        let xStart = pad
                        let xSpan = max(1, size.width - pad * 2)
                        let midY = size.height / 2
                        for i in 0...tickCount {
                            let tx = xStart + xSpan * CGFloat(i) / CGFloat(tickCount)
                            let major = i % 6 == 0
                            let th: CGFloat = major ? 15 : 8
                            var line = Path()
                            line.move(to: CGPoint(x: tx, y: midY - th / 2))
                            line.addLine(to: CGPoint(x: tx, y: midY + th / 2))
                            c.stroke(line, with: .color(t.fg.opacity(major ? 0.34 : 0.17)), lineWidth: 1)
                        }
                    }
                    .allowsHitTesting(false)

                    // Machined circular metallic thumb with glowing slit
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: t.lightText
                                        ? [Color(hex: 0x5B6D85), Color(hex: 0x2B3748), Color(hex: 0x18202C)]
                                        : [.white, Color(hex: 0xE2E8F0), Color(hex: 0xCBD5E1)],
                                    center: UnitPoint(x: 0.35, y: 0.28),
                                    startRadius: 0,
                                    endRadius: thumbD * 0.72
                                )
                            )
                            .overlay(
                                Circle().strokeBorder(
                                    LinearGradient(colors: [.white.opacity(t.lightText ? 0.45 : 0.95), .black.opacity(0.25)],
                                                   startPoint: .top, endPoint: .bottom),
                                    lineWidth: 1.1
                                )
                            )
                            .shadow(color: .black.opacity(t.lightText ? 0.55 : 0.22), radius: 5, y: 2)

                        Capsule()
                            .fill(t.lightText ? Color(hex: 0xEEF6FF) : t.controlColor)
                            .frame(width: 2.4, height: 13)
                            .shadow(color: (t.lightText ? Color(hex: 0x9ED8FF) : t.controlColor).opacity(0.85), radius: 3)
                    }
                    .frame(width: thumbD, height: thumbD)
                    .position(x: x, y: h / 2)
                }
                .frame(height: h)
                .contentShape(trackShape)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { g in
                        let f = min(1, max(0, (g.location.x - pad) / max(1, w - pad * 2)))
                        let next = range.lowerBound + Int((f * CGFloat(stepsCount)).rounded()) * step
                        if next != value {
                            value = next
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                    }
                )
            }
            .frame(height: 38)
        }
        .focusable()
        .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in value = max(range.lowerBound, value - step); return .handled }
        .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in value = min(range.upperBound, value + step); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            default: break
            }
        }
    }
}

/// A row of discrete dots, e.g. the last ten seconds before a break.
struct DotCount: View {
    var total: Int
    var lit: Int
    var color: Color
    var size: CGFloat = 6
    @Environment(\.theme) private var t
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<total, id: \.self) { i in
                Circle().fill(i < lit ? color.opacity(0.55 + 0.045 * Double(i)) : t.track)
                    .frame(width: size, height: size)
                    .shadow(color: i < lit && t.glow > 0 ? color.opacity(0.6) : .clear, radius: 3)
                if i < total - 1 { Spacer(minLength: 2) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Small uppercase heading over a group in Settings.
struct GroupHeading: View {
    var text: String
    @Environment(\.theme) private var t
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).tracking(1.3).textCase(.uppercase)
            .foregroundStyle(t.muted).padding(.horizontal, 8).padding(.top, 6)
    }
}

/// A well that groups rows, like the system's grouped form but in the theme's materials.
struct Well<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(22, t.tileRadius + 6), style: .continuous)
        if t.porcelain {
            VStack(spacing: 0) { content }.porcelainRaised(shape, t, lift: 0.8)
        } else if t.studioGlass {
            VStack(spacing: 0) { content }
                .background(StudioGlassSurface(shape: shape, highlighted: false, tint: t.well))
        } else {
            VStack(spacing: 0) { content }
                .background(t.well, in: shape)
                .overlay(shape.strokeBorder(t.rim2, lineWidth: t.id == .highContrast ? 2 : 1))
        }
    }
}

// MARK: - Studio Glass optical surfaces (Glass theme)

/// Smoked frosted glass slab with a diagonal studio reflection and directional specular rim.
struct StudioGlassBackdrop<S: InsettableShape>: View {
    var shape: S
    var glow: Color
    var glowY: CGFloat
    var windowBlur: Bool
    @Environment(\.theme) private var t

    var body: some View {
        let d = t.dark
        ZStack {
            if windowBlur {
                BehindWindowBlur(dark: d, material: d ? .hudWindow : .popover)
            }
            LinearGradient(
                colors: d
                    ? [Color(hex: 0x191B20, 0.54), Color(hex: 0x22252C, 0.44)]
                    : [Color(hex: 0xF9FBFD, 0.60), Color(hex: 0xEAEFF5, 0.46)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Subtle diagonal studio sheen sweeping across the pane
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(d ? 0.02 : 0.06), location: 0.00),
                    .init(color: .white.opacity(d ? 0.13 : 0.34), location: 0.24),
                    .init(color: .white.opacity(d ? 0.03 : 0.10), location: 0.52),
                    .init(color: .white.opacity(d ? 0.09 : 0.24), location: 0.78),
                    .init(color: .white.opacity(d ? 0.01 : 0.04), location: 1.00),
                ],
                startPoint: UnitPoint(x: 0.06, y: 0.0),
                endPoint: UnitPoint(x: 0.94, y: 1.0)
            )
            if t.glow > 0 {
                EllipticalGradient(colors: [glow.opacity(t.glow), .clear],
                                   center: UnitPoint(x: 0.5, y: glowY),
                                   startRadiusFraction: 0, endRadiusFraction: 0.45)
            }
        }
        .clipShape(shape)
    }
}

/// Shared smoked frosted lens fill + directional specular hairline rim for controls, rows, and wells.
struct StudioGlassSurface<S: InsettableShape>: View {
    var shape: S
    var highlighted: Bool
    var tint: Color
    @Environment(\.theme) private var t

    var body: some View {
        let d = t.dark
        ZStack {
            shape.fill(tint)
            if highlighted {
                shape.fill(
                    LinearGradient(
                        colors: [.white.opacity(d ? 0.20 : 0.55), .white.opacity(d ? 0.07 : 0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            } else {
                shape.fill(
                    LinearGradient(
                        colors: [.white.opacity(d ? 0.07 : 0.30), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
        }
        .overlay(StudioGlassRim(shape: shape, dark: d, strength: highlighted ? 1.15 : 0.75))
    }
}

/// Directional specular hairline border matching top-left & bottom-right optical glass reflections.
struct StudioGlassRim<S: InsettableShape>: View {
    var shape: S
    var dark: Bool
    var strength: Double = 1.0

    var body: some View {
        let top = min(1.0, (dark ? 0.46 : 0.92) * strength)
        let side = min(1.0, (dark ? 0.08 : 0.26) * strength)
        let corner = min(1.0, (dark ? 0.28 : 0.68) * strength)
        return shape.strokeBorder(
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(top), location: 0.0),
                    .init(color: .white.opacity(side), location: 0.36),
                    .init(color: .white.opacity(side * 0.7), location: 0.64),
                    .init(color: .white.opacity(corner), location: 1.0),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 1
        )
    }
}

struct WellRow<Content: View>: View {
    var divider = true
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(t.rim2).frame(height: 1).padding(.leading, 16) }
            content.padding(.horizontal, 16).padding(.vertical, 11)
        }
    }
}
