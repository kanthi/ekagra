import AppKit
import EkagraCore
import SwiftUI

// Building blocks every Aura Prism Bento surface uses.

private struct LiveWindowBlurKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Set to false in off-screen snapshot tests where no NSWindow compositor exists behind the view.
    var liveWindowBlur: Bool {
        get { self[LiveWindowBlurKey.self] }
        set { self[LiveWindowBlurKey.self] = newValue }
    }
}

// MARK: - Card & Prism Bento Surfaces

extension View {
    /// Aura Prism Bento glass slab: translucent behind-window blur, subtle ambient glow, and crisp specular rim.
    func themeCard(glow: Color, radius: CGFloat = 32, glowY: CGFloat = 0.48, shadow: Bool = true, activeBlur: Bool = true) -> some View {
        modifier(ThemeCard(glow: glow, radius: radius, glowY: glowY, shadow: shadow, activeBlur: activeBlur))
    }
}

struct ThemeCard: ViewModifier {
    var glow: Color
    var radius: CGFloat
    var glowY: CGFloat
    var shadow: Bool
    var activeBlur: Bool = true
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.liveWindowBlur) private var windowBlur

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(radius, t.radius), style: .continuous)
        content
            .background {
                ZStack {
                    if reduce || t.highContrast {
                        t.shellTop
                    } else {
                        if windowBlur {
                            BehindWindowBlur(
                                dark: t.dark,
                                material: t.dark ? .hudWindow : .fullScreenUI,
                                state: activeBlur ? .active : .followsWindowActiveState
                            )
                        }
                        LinearGradient(colors: [t.shellTop, t.shellBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                        EllipticalGradient(
                            colors: [t.dark ? Color.white.opacity(0.06) : Color.white.opacity(0.45), .clear],
                            center: UnitPoint(x: 0.16, y: 0.10),
                            startRadiusFraction: 0,
                            endRadiusFraction: 0.58
                        )
                    }
                    if t.glow > 0 {
                        EllipticalGradient(
                            colors: [glow.opacity(t.glow * (t.dark ? 0.45 : 0.35)), .clear],
                            center: UnitPoint(x: 0.5, y: glowY),
                            startRadiusFraction: 0,
                            endRadiusFraction: 0.48
                        )
                    }
                }
                .clipShape(shape)
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [t.highlight, t.rim, t.rim2], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: t.rimWidth
                )
            )
            .shadow(color: .black.opacity(shadow ? t.shadow : 0), radius: t.dark ? 22 : 16, y: 10)
    }
}

/// Iridescent Prism Bento sub-card wash (pastel tomato-peach + sage-mint mist, zero violet).
struct PrismBentoSurface<S: InsettableShape>: View {
    var shape: S
    var isBreak = false
    var iridescent = true
    @Environment(\.theme) private var t

    var body: some View {
        ZStack {
            t.bentoBg
            if iridescent && !t.highContrast {
                let a = isBreak ? t.prismBreakA : t.prismFocusA
                let b = isBreak ? t.prismBreakB : t.prismFocusB
                let c = isBreak ? t.prismBreakC : t.prismFocusC
                EllipticalGradient(colors: [a, .clear], center: UnitPoint(x: 0.14, y: 0.16), startRadiusFraction: 0, endRadiusFraction: 0.68)
                EllipticalGradient(colors: [b, .clear], center: UnitPoint(x: 0.88, y: 0.12), startRadiusFraction: 0, endRadiusFraction: 0.66)
                EllipticalGradient(colors: [c, .clear], center: UnitPoint(x: 0.80, y: 0.92), startRadiusFraction: 0, endRadiusFraction: 0.68)
            }
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [t.highlight.opacity(t.dark ? 0.55 : 0.9), t.rim2], startPoint: .top, endPoint: .bottom),
                lineWidth: t.highContrast ? 1.5 : 1
            )
        )
        .shadow(color: .black.opacity(t.dark ? 0.28 : 0.06), radius: 10, y: 4)
    }
}

/// The desktop, blurred, behind a window or panel.
struct BehindWindowBlur: NSViewRepresentable {
    var dark: Bool
    var material: NSVisualEffectView.Material?
    var state: NSVisualEffectView.State = .active
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        updateNSView(v, context: context)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material ?? (dark ? .hudWindow : .fullScreenUI)
        v.state = state
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
}

// MARK: - Numbers

extension View {
    func themeNumerals(_ accent: Color) -> some View { modifier(Numerals(accent: accent)) }
}

private struct Numerals: ViewModifier {
    var accent: Color
    @Environment(\.theme) private var t
    func body(content: Content) -> some View {
        content.shadow(color: t.numeralShadow ?? .clear, radius: 6, y: 1)
    }
}

/// Redraws its content on every clock tick without rebuilding static chrome.
struct Ticking<Content: View>: View {
    @ObservedObject var clock: AppModel.Clock
    @ViewBuilder var content: () -> Content
    var body: some View { content() }
}

/// Minutes and seconds in SF Pro tabular numerals, seconds dimmed.
struct ClockText: View {
    var seconds: TimeInterval
    var size: CGFloat
    var accent: Color
    var prefix: String?
    var suffix: String?
    @Environment(\.theme) private var t
    var body: some View {
        var text = Num.clock(seconds, dim: t.dim)
        if let prefix { text = Text(prefix).foregroundColor(accent) + text }
        if let suffix { text = text + Text(suffix).font(.system(size: size * 0.42, weight: .regular)).foregroundColor(t.dim) }
        return text
            .font(t.num(size)).tracking(size * t.numeralTracking).monospacedDigit()
            .foregroundStyle(t.fg).lineLimit(1).minimumScaleFactor(0.72).allowsTightening(true)
            .themeNumerals(accent)
    }
}

enum Num {
    /// "18" bright, ":42" dim.
    static func clock(_ seconds: TimeInterval, dim: Color) -> Text {
        let c = HistoryMath.clock(seconds)
        let parts = c.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return Text(c) }
        return Text(parts[0]) + Text(":" + parts[1]).foregroundColor(dim)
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

// MARK: - Bento Tiles

struct FrostTile<Content: View>: View {
    var flip = false
    var cool = false
    var compact = false
    var iridescent = true
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.tileRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, compact ? 13 : 14)
            .padding(.top, compact ? 10 : 12)
            .padding(.bottom, compact ? 10 : 12)
            .frame(maxWidth: .infinity, minHeight: compact ? 82 : 96, maxHeight: compact ? 92 : 108, alignment: .topLeading)
            .background {
                PrismBentoSurface(shape: shape, isBreak: cool, iridescent: iridescent)
            }
            .foregroundStyle(t.fg)
    }
}

struct TileText: View {
    var key: String
    var value: Text
    var note: String?
    var compact = false
    @Environment(\.theme) private var t
    var body: some View {
        Text(key).font(.system(size: compact ? 11.5 : 12.5)).foregroundStyle(t.muted)
        Spacer(minLength: compact ? 4 : 6)
        value.font(t.num(compact ? 23 : 26)).tracking(compact ? -0.6 : -0.9).monospacedDigit().foregroundStyle(t.fg)
            .lineLimit(1).minimumScaleFactor(0.6)
        if let note {
            Text(note).font(.system(size: compact ? 11 : 11.5)).foregroundStyle(t.muted).padding(.top, 2).lineLimit(1)
        }
    }
}

// MARK: - Pill

struct Pill: View {
    var text: String
    var dot: Color?
    /// Positive shows a pastel green ▲, negative a pastel tomato ▼.
    var trend: Int?
    @Environment(\.theme) private var t

    var body: some View {
        HStack(spacing: 7) {
            if let dot {
                Circle().fill(dot).frame(width: 7, height: 7)
                    .shadow(color: t.glow > 0 ? dot : .clear, radius: 4)
            }
            if let trend {
                Triangle().fill(trend >= 0 ? t.brk : t.focus)
                    .frame(width: 9, height: 6.5).rotationEffect(.degrees(trend >= 0 ? 0 : 180))
            }
            Text(text).font(.system(size: 12.5, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .foregroundStyle(t.fg)
        .padding(.horizontal, 13).padding(.vertical, 5.5)
        .background(t.bentoBg, in: Capsule())
        .overlay(Capsule().strokeBorder(t.rim2, lineWidth: t.highContrast ? 1.5 : 1))
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() }
    }
}

// MARK: - Buttons (Translucent Glass Glow + Spherical Glass Lenses, zero white or clay)

struct ThemeButtonStyle: ButtonStyle {
    enum Kind { case primary(Color), glass, orbGlass(Color) }
    var kind: Kind
    var height: CGFloat = 42
    var fill = true
    var iconOnly = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, kind: kind, height: height, fill: fill, iconOnly: iconOnly)
    }

    private struct BodyView: View {
        var configuration: Configuration
        var kind: Kind
        var height: CGFloat
        var fill: Bool
        var iconOnly: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.theme) private var t

        private var glowAccent: Color? {
            switch kind {
            case .primary(let c), .orbGlass(let c): return c
            case .glass: return nil
            }
        }

        var body: some View {
            let h = height
            let shape = RoundedRectangle(cornerRadius: min(t.buttonRadius, h / 2), style: .continuous)
            let accent = glowAccent
            let isHighlighted = accent != nil
            let activeHover = hovering && enabled

            configuration.label
                .font(.system(size: h < 38 ? 12.5 : 14, weight: isHighlighted ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .allowsTightening(true)
                .padding(.horizontal, iconOnly ? 0 : (h < 38 ? 12 : 16))
                .frame(maxWidth: fill && !iconOnly ? .infinity : nil)
                .frame(width: iconOnly ? h : nil, height: h)
                .foregroundStyle(accent.map { t.ctaInk(for: $0) } ?? t.fg)
                .background {
                    if let accent {
                        glassGlowFill(accent: accent, shape: shape, pressed: configuration.isPressed, hovering: activeHover)
                    } else {
                        lensFill(shape: shape, pressed: configuration.isPressed, hovering: activeHover, isCircle: iconOnly)
                    }
                }
                .overlay {
                    if let accent {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    accent.opacity(t.dark ? (activeHover ? 0.80 : 0.65) : (activeHover ? 0.74 : 0.60)),
                                    Color.white.opacity(t.dark ? (activeHover ? 0.36 : 0.28) : 0.88),
                                    accent.opacity(activeHover ? 0.62 : 0.45),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: t.highContrast ? 2 : 1.25
                        )
                    } else {
                        shape.strokeBorder(activeHover ? t.highlight : t.rim2, lineWidth: t.highContrast ? 1.75 : 1)
                    }
                }
                .shadow(
                    color: accent.map { $0.opacity(t.glow > 0 ? (configuration.isPressed ? 0.28 : (activeHover ? 0.52 : 0.40)) : 0) }
                        ?? Color.black.opacity(t.dark ? 0.34 : 0.08),
                    radius: isHighlighted ? (activeHover ? 16 : 14) : 8,
                    y: isHighlighted ? 2 : 4
                )
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .opacity(enabled ? 1 : 0.45)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }

        /// Subtle translucent frosted glass infused with pastel accent edge luminance (NO solid white or clay).
        @ViewBuilder
        private func glassGlowFill<S: Shape>(accent: Color, shape: S, pressed: Bool, hovering: Bool) -> some View {
            let baseAlpha = t.dark ? (pressed ? 0.12 : (hovering ? 0.10 : 0.08)) : (pressed ? 0.40 : (hovering ? 0.36 : 0.32))
            let tintAlpha = t.dark ? (pressed ? 0.36 : (hovering ? 0.31 : 0.28)) : (pressed ? 0.32 : (hovering ? 0.27 : 0.24))
            let hi = accent == t.brk ? t.brkHi : t.focusHi
            ZStack {
                shape.fill(Color.white.opacity(baseAlpha))
                shape.fill(
                    RadialGradient(
                        colors: [accent.opacity(tintAlpha), .clear],
                        center: UnitPoint(x: 0.16, y: 0.5),
                        startRadius: 0,
                        endRadius: 140
                    )
                )
                shape.fill(
                    RadialGradient(
                        colors: [hi.opacity(tintAlpha * 0.85), .clear],
                        center: UnitPoint(x: 0.85, y: 0.5),
                        startRadius: 0,
                        endRadius: 140
                    )
                )
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(t.dark ? 0.18 : 0.55), .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
            }
        }

        /// Clear translucent spherical/capsule glass lens for secondary actions.
        @ViewBuilder
        private func lensFill<S: Shape>(shape: S, pressed: Bool, hovering: Bool, isCircle: Bool) -> some View {
            let lift = hovering ? 1.14 : 1.0
            if t.highContrast {
                shape.fill(t.bentoBg)
            } else if isCircle {
                shape.fill(
                    RadialGradient(
                        colors: [
                            t.lensTop.opacity((pressed ? 1.2 : 1) * lift),
                            t.lensMid.opacity(lift),
                            t.lensBottom,
                        ],
                        center: UnitPoint(x: 0.32, y: 0.28),
                        startRadius: 0,
                        endRadius: 34
                    )
                )
            } else {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity((t.dark ? (pressed ? 0.14 : 0.08) : (pressed ? 0.36 : 0.26)) * lift),
                            Color.white.opacity((t.dark ? 0.04 : 0.14) * lift),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
    }
}

extension View {
    func themedButton(_ kind: ThemeButtonStyle.Kind, height: CGFloat = 42, fill: Bool = true, iconOnly: Bool = false) -> some View {
        buttonStyle(ThemeButtonStyle(kind: kind, height: height, fill: fill, iconOnly: iconOnly))
    }
}

extension ButtonStyle where Self == ThemeButtonStyle {
    static func themed(_ kind: ThemeButtonStyle.Kind, height: CGFloat = 42, fill: Bool = true, iconOnly: Bool = false) -> ThemeButtonStyle {
        ThemeButtonStyle(kind: kind, height: height, fill: fill, iconOnly: iconOnly)
    }
}

// MARK: - Controls for Settings & History

/// Translucent glass switch: pastel glow track when on + frosted glass bead.
struct ThemeSwitch: ToggleStyle {
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        HStack(spacing: 12) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            Button { configuration.isOn.toggle() } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(on ? t.controlColor.opacity(t.dark ? 0.42 : 0.36) : t.track)
                        .overlay(
                            Capsule().strokeBorder(
                                on ? t.controlColor.opacity(0.70) : t.rim2,
                                lineWidth: 1
                            )
                        )
                        .shadow(color: on && t.glow > 0 ? t.controlColor.opacity(0.45) : .clear, radius: 7)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.white.opacity(t.dark ? 0.56 : 0.86),
                                    Color.white.opacity(t.dark ? 0.24 : 0.54),
                                ],
                                center: UnitPoint(x: 0.35, y: 0.30),
                                startRadius: 0,
                                endRadius: 16
                            )
                        )
                        .overlay(Circle().strokeBorder(Color.white.opacity(t.dark ? 0.50 : 0.90), lineWidth: 0.9))
                        .frame(width: 20, height: 20)
                        .shadow(color: .black.opacity(t.dark ? 0.42 : 0.20), radius: 3, y: 1)
                        .padding(2)
                }
                .frame(width: 44, height: 25)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: on)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text(on ? "On" : "Off"))
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

/// Segmented bento chip track: selected tab uses translucent tinted glass glow (zero solid white).
struct ChipPicker<T: Hashable>: View {
    @Binding var selection: T
    var options: [(T, String)]
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (v, title) = options[i]
                let selected = selection == v
                Button {
                    if reduceMotion {
                        selection = v
                    } else {
                        withAnimation(.easeOut(duration: 0.15)) { selection = v }
                    }
                } label: {
                    Text(title)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .foregroundStyle(selected ? t.ctaInk(for: t.controlColor) : t.muted)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(t.controlColor.opacity(t.dark ? 0.24 : 0.18))
                                    .overlay(
                                        Capsule().fill(Color.white.opacity(t.dark ? 0.08 : 0.28))
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            t.controlColor.opacity(t.dark ? 0.58 : 0.56),
                                            lineWidth: 1
                                        )
                                    )
                                    .shadow(color: t.controlColor.opacity(t.glow > 0 ? 0.35 : 0), radius: 7)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(t.bentoBg, in: Capsule())
        .overlay(Capsule().strokeBorder(t.rim2, lineWidth: t.highContrast ? 1.5 : 1))
    }
}

/// A slider drawn as dots, one per step.
struct DotStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int
    var unit: String
    @Environment(\.theme) private var t
    @Environment(\.liveWindowBlur) private var liveWindowBlur

    private var count: Int { (range.upperBound - range.lowerBound) / step + 1 }
    private var index: Int { (value - range.lowerBound) / step }

    var body: some View {
        let content = HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                let cur = i == index
                Circle().fill(cur ? t.controlColor : (i < index ? t.fg.opacity(0.75) : t.track))
                    .frame(width: cur ? 10 : 6.5, height: cur ? 10 : 6.5)
                    .shadow(color: cur && t.glow > 0 ? t.controlColor.opacity(0.85) : .clear, radius: 5)
                    .frame(width: 13, height: 22)
                    .contentShape(Rectangle())
                    .onTapGesture { value = range.lowerBound + i * step }
            }
            Num.value("\(value)", unit: " \(unit)", dim: t.dim)
                .font(.system(size: 14, weight: .medium)).monospacedDigit()
                .frame(minWidth: 66, alignment: .trailing)
        }
        .help("Click a dot or press Left/Right arrow keys to adjust")
        .accessibilityElement(children: .ignore)
        .accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            default: break
            }
        }

        if liveWindowBlur {
            content
                .modifier(DotStepperFocusModifier(
                    onDecrement: { value = max(range.lowerBound, value - step) },
                    onIncrement: { value = min(range.upperBound, value + step) }
                ))
        } else {
            content
        }
    }
}

private struct DotStepperFocusModifier: ViewModifier {
    var onDecrement: () -> Void
    var onIncrement: () -> Void
    @FocusState private var isFocused: Bool
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let focused = isFocused
        content
            .background {
                if focused {
                    Capsule()
                        .fill(t.controlColor.opacity(t.dark ? 0.13 : 0.09))
                        .overlay(
                            Capsule()
                                .fill(Color.white.opacity(t.dark ? 0.03 : 0.16))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    t.highContrast ? t.fg.opacity(0.6) : .clear,
                                    lineWidth: t.highContrast ? 1.5 : 0
                                )
                        )
                        .shadow(color: t.glow > 0 ? t.controlColor.opacity(t.dark ? 0.34 : 0.24) : .clear, radius: 9)
                        .padding(.horizontal, -9)
                        .padding(.vertical, -3)
                        .transition(.opacity.animation(reduceMotion ? nil : .easeOut(duration: 0.18)))
                }
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in onDecrement(); return .handled }
            .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in onIncrement(); return .handled }
    }
}

/// Small uppercase heading over a group in Settings.
struct GroupHeading: View {
    var text: String
    @Environment(\.theme) private var t
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).tracking(1.2).textCase(.uppercase)
            .foregroundStyle(t.muted).padding(.horizontal, 8).padding(.top, 6)
    }
}

/// A frosted bento well that groups rows in Settings and History.
struct Well<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.tileRadius, style: .continuous)
        VStack(spacing: 0) { content }
            .background(t.wellBg, in: shape)
            .overlay(shape.strokeBorder(t.rim2, lineWidth: t.highContrast ? 2 : 1))
    }
}

struct WellRow<Content: View>: View {
    var divider = true
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(t.divider).frame(height: 1).padding(.leading, 16) }
            content.padding(.horizontal, 16).padding(.vertical, 11)
        }
    }
}
