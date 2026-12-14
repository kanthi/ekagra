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

/// Minutes and seconds rendered in the user's chosen `TimerFont` (Dot Matrix, Hairline, Rounded, Ultra-Light, Mono, or Serif).
struct ClockText: View {
    var seconds: TimeInterval
    var size: CGFloat
    var accent: Color
    var prefix: String?
    var suffix: String?
    var compactMinutes = false
    @Environment(\.theme) private var t

    private var clockString: String {
        let raw = HistoryMath.clock(seconds)
        if compactMinutes, raw.hasPrefix("0"), raw.count == 5 {
            return String(raw.dropFirst())
        }
        return raw
    }

    var body: some View {
        switch t.timerFont {
        case .dotMatrix:
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                VectorClockCanvas(
                    clockString: clockString,
                    prefix: prefix,
                    height: size * 0.66,
                    accent: accent,
                    style: .dotMatrix,
                    fg: t.fg,
                    dim: t.dim,
                    dark: t.dark,
                    glow: t.glow
                )
                if let suffix {
                    Text(suffix)
                        .font(.system(size: size * 0.42, weight: .regular))
                        .foregroundStyle(t.dim)
                }
            }
        case .hairline:
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                VectorClockCanvas(
                    clockString: clockString,
                    prefix: prefix,
                    height: size * 0.68,
                    accent: accent,
                    style: .hairline,
                    fg: t.fg,
                    dim: t.dim,
                    dark: t.dark,
                    glow: t.glow
                )
                if let suffix {
                    Text(suffix)
                        .font(.system(size: size * 0.42, weight: .regular))
                        .foregroundStyle(t.dim)
                }
            }
        case .rounded, .ultraLight, .mono, .serif:
            let parts = clockString.split(separator: ":", maxSplits: 1)
            let base: Text = parts.count == 2
                ? Text(parts[0]) + Text(":" + parts[1]).foregroundColor(t.dim)
                : Text(clockString)
            let prefixed = prefix.map { Text($0).foregroundColor(accent) + base } ?? base
            let full = suffix.map {
                prefixed + Text($0).font(.system(size: size * 0.42, weight: .regular)).foregroundColor(t.dim)
            } ?? prefixed
            full
                .font(t.num(size))
                .tracking(size * t.effectiveNumeralTracking)
                .monospacedDigit()
                .foregroundStyle(t.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .themeNumerals(accent)
        }
    }
}

/// Precision Retina-sharp vector clock renderer for Aura Dot Matrix (Nothing OS style)
/// and Geometric Hairline Segment (Braun / Teenage Engineering style).
struct VectorClockCanvas: View {
    enum Style { case dotMatrix, hairline }

    var clockString: String
    var prefix: String?
    var height: CGFloat
    var accent: Color
    var style: Style
    var fg: Color
    var dim: Color
    var dark: Bool
    var glow: Double
    var widthLimit: CGFloat? = nil
    var boldDots = false

    private static let dotGlyphs: [Character: [UInt8]] = [
        // Each row is a 5-bit mask (MSB = col 0, LSB = col 4), 7 rows tall.
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        "+": [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
    ]

    // 7-segment bitmask: bit 0=top, 1=topLeft, 2=topRight, 3=mid, 4=botLeft, 5=botRight, 6=bot.
    private static let segGlyphs: [Character: UInt8] = [
        "0": 0b1110111, "1": 0b0100100, "2": 0b1011101, "3": 0b1101101, "4": 0b0101110,
        "5": 0b1101011, "6": 0b1111011, "7": 0b0100101, "8": 0b1111111, "9": 0b1101111,
    ]

    private var tokens: [Character] {
        var out: [Character] = []
        if let prefix { out.append(contentsOf: prefix) }
        out.append(contentsOf: clockString)
        return out
    }

    private func totalWidth(for h: CGFloat) -> CGFloat {
        switch style {
        case .dotMatrix:
            let step = h / 7.0
            let digitW = step * 5.0
            let colonW = step * 2.1
            let gap = step * 0.92
            var w: CGFloat = 0
            for (i, ch) in tokens.enumerated() {
                if i > 0 { w += gap }
                w += (ch == ":") ? colonW : digitW
            }
            return w
        case .hairline:
            let dw = h * 0.54
            let colonW = h * 0.28
            let gap = h * 0.22
            var w: CGFloat = 0
            for (i, ch) in tokens.enumerated() {
                if i > 0 { w += gap }
                w += (ch == ":") ? colonW : (ch == "+" ? dw * 0.72 : dw)
            }
            return w
        }
    }

    var body: some View {
        let naturalHeight = max(10, height)
        let naturalWidth = totalWidth(for: naturalHeight)
        let w = min(widthLimit ?? naturalWidth, naturalWidth)
        let h = naturalWidth > w ? naturalHeight * w / naturalWidth : naturalHeight
        let toks = tokens
        Canvas { ctx, size in
            switch style {
            case .dotMatrix:
                drawDotMatrix(ctx: ctx, size: size, tokens: toks)
            case .hairline:
                drawHairline(ctx: ctx, size: size, tokens: toks)
            }
        }
        .frame(width: w, height: h)
        .accessibilityLabel((prefix ?? "") + clockString)
    }

    private func drawDotMatrix(ctx: GraphicsContext, size: CGSize, tokens: [Character]) {
        let step = size.height / 7.0
        let digitW = step * 5.0
        let colonW = step * 2.1
        let gap = step * 0.92
        let r = max(0.7, step * (boldDots ? 0.455 : 0.365))
        let ghostR = max(0.7, step * 0.365) * 0.72
        let ghostColor = dark ? Color.white.opacity(0.05) : Color.black.opacity(0.055)

        var x: CGFloat = 0
        var afterColon = false

        for (i, ch) in tokens.enumerated() {
            if i > 0 { x += gap }
            if ch == ":" {
                afterColon = true
                let cx = x + colonW / 2
                let cr = r * 0.96
                for rowY in [2.0, 4.5] {
                    let cy = CGFloat(rowY) * step + step / 2
                    let rect = CGRect(x: cx - cr, y: cy - cr, width: cr * 2, height: cr * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(accent.opacity(0.90)))
                }
                x += colonW
                continue
            }
            let glyph = Self.dotGlyphs[ch] ?? Self.dotGlyphs["0"]!
            let isPrefix = ch == "+"
            let activeColor = isPrefix ? accent : (afterColon ? dim : fg)
            let shouldGlow = dark && glow > 0 && !afterColon && !isPrefix && size.height >= 24

            var lit = Path()
            var ghosts = Path()
            var bloom = Path()
            for row in 0..<7 {
                let bits = glyph[row]
                for col in 0..<5 {
                    let on = (bits & (1 << (4 - col))) != 0
                    let cx = x + CGFloat(col) * step + step / 2
                    let cy = CGFloat(row) * step + step / 2
                    if on {
                        if shouldGlow {
                            let gr = r * 1.48
                            bloom.addEllipse(in: CGRect(x: cx - gr, y: cy - gr, width: gr * 2, height: gr * 2))
                        }
                        lit.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                    } else if !isPrefix && size.height >= 18 {
                        ghosts.addEllipse(in: CGRect(x: cx - ghostR, y: cy - ghostR, width: ghostR * 2, height: ghostR * 2))
                    }
                }
            }
            if shouldGlow { ctx.fill(bloom, with: .color(Color.white.opacity(0.14))) }
            ctx.fill(lit, with: .color(activeColor))
            if !ghosts.isEmpty { ctx.fill(ghosts, with: .color(ghostColor)) }
            x += digitW
        }
    }

    private func drawHairline(ctx: GraphicsContext, size: CGSize, tokens: [Character]) {
        let h = size.height
        let dw = h * 0.54
        let colonW = h * 0.28
        let gap = h * 0.22
        let sw = max(1.2, h * 0.056)
        let pad = sw * 0.85
        let ghostColor = dark ? Color.white.opacity(0.055) : Color.black.opacity(0.055)
        let strokeStyle = StrokeStyle(lineWidth: sw, lineCap: .round)

        var x: CGFloat = 0
        var afterColon = false

        for (i, ch) in tokens.enumerated() {
            if i > 0 { x += gap }
            if ch == ":" {
                afterColon = true
                let cx = x + colonW / 2
                let cr = max(1.0, sw * 0.78)
                for frac in [0.33, 0.67] {
                    let cy = h * CGFloat(frac)
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - cr, y: cy - cr, width: cr * 2, height: cr * 2)),
                             with: .color(accent.opacity(0.90)))
                }
                x += colonW
                continue
            }
            if ch == "+" {
                let pw = dw * 0.72
                let cx = x + pw / 2
                let cy = h / 2
                let arm = pw * 0.36
                var p = Path()
                p.move(to: CGPoint(x: cx - arm, y: cy)); p.addLine(to: CGPoint(x: cx + arm, y: cy))
                p.move(to: CGPoint(x: cx, y: cy - arm)); p.addLine(to: CGPoint(x: cx, y: cy + arm))
                ctx.stroke(p, with: .color(accent), style: strokeStyle)
                x += pw
                continue
            }

            let mask = Self.segGlyphs[ch] ?? Self.segGlyphs["0"]!
            let color = afterColon ? dim : fg
            let x0 = x + pad, x1 = x + dw - pad
            let y0 = pad, ym = h / 2, y1 = h - pad
            let inset = sw * 0.95
            let segs: [(CGPoint, CGPoint)] = [
                (CGPoint(x: x0 + inset, y: y0), CGPoint(x: x1 - inset, y: y0)),
                (CGPoint(x: x0, y: y0 + inset), CGPoint(x: x0, y: ym - inset)),
                (CGPoint(x: x1, y: y0 + inset), CGPoint(x: x1, y: ym - inset)),
                (CGPoint(x: x0 + inset, y: ym), CGPoint(x: x1 - inset, y: ym)),
                (CGPoint(x: x0, y: ym + inset), CGPoint(x: x0, y: y1 - inset)),
                (CGPoint(x: x1, y: ym + inset), CGPoint(x: x1, y: y1 - inset)),
                (CGPoint(x: x0 + inset, y: y1), CGPoint(x: x1 - inset, y: y1)),
            ]
            for (bit, seg) in segs.enumerated() {
                let on = (mask & (1 << bit)) != 0
                if !on && h < 18 { continue }
                var p = Path()
                p.move(to: seg.0); p.addLine(to: seg.1)
                ctx.stroke(p, with: .color(on ? color : ghostColor), style: strokeStyle)
            }
            x += dw
        }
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

/// Large History hero duration rendered in the user's chosen `TimerFont` (defaulting to Aura Dot Matrix).
struct DurationHeroText: View {
    var minutes: Int
    var accent: Color
    var height: CGFloat = 34
    @Environment(\.theme) private var t

    private var dotMatrixText: String {
        if minutes >= 60 {
            return "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m"
        }
        return "\(minutes)m"
    }

    var body: some View {
        switch t.timerFont {
        case .dotMatrix:
            DotMatrixDurationCanvas(
                text: dotMatrixText,
                height: height,
                fg: t.fg,
                dim: t.dim,
                accent: accent,
                dark: t.dark,
                glow: t.glow
            )
            .accessibilityLabel(HistoryMath.duration(minutes: minutes))
        case .hairline:
            HairlineDurationRow(minutes: minutes, height: height, accent: accent, t: t)
                .accessibilityLabel(HistoryMath.duration(minutes: minutes))
        case .rounded, .ultraLight, .mono, .serif:
            Num.duration(minutes: minutes, dim: t.dim)
                .font(t.num(44))
                .tracking(44 * t.effectiveNumeralTracking)
                .monospacedDigit()
                .foregroundStyle(t.fg)
                .themeNumerals(accent)
        }
    }
}

/// Precision 1A OLED 5×7 dot-matrix renderer for History duration totals (`10h 35m`, `45m`).
private struct DotMatrixDurationCanvas: View {
    var text: String
    var height: CGFloat
    var fg: Color
    var dim: Color
    var accent: Color
    var dark: Bool
    var glow: Double

    private static let glyphs: [Character: [UInt8]] = [
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        "h": [0b10000, 0b10000, 0b10110, 0b11001, 0b10001, 0b10001, 0b10001],
        "m": [0b00000, 0b00000, 0b11010, 0b10101, 0b10101, 0b10001, 0b10001],
    ]

    private func layoutWidth(step: CGFloat) -> CGFloat {
        let digitW = step * 5.0
        let spaceW = step * 1.9
        let gap = step * 0.92
        let chars = Array(text)
        var w: CGFloat = 0
        for (i, ch) in chars.enumerated() {
            if i > 0 { w += gap }
            w += (ch == " ") ? spaceW : digitW
        }
        return max(12, w)
    }

    var body: some View {
        let h = max(18, height)
        let step = h / 7.0
        let w = layoutWidth(step: step)
        let pad: CGFloat = 4
        Canvas { ctx, _ in
            let chars = Array(text)
            let digitW = step * 5.0
            let spaceW = step * 1.9
            let gap = step * 0.92
            let r = max(1.1, step * 0.365)
            let unitR = r * 0.90
            let ghostR = r * 0.56
            let ghostColor = dark ? Color.white.opacity(0.055) : Color.black.opacity(0.055)

            var x: CGFloat = pad
            for (i, ch) in chars.enumerated() {
                if i > 0 { x += gap }
                if ch == " " {
                    x += spaceW
                    continue
                }
                guard let glyph = Self.glyphs[ch] else {
                    x += digitW
                    continue
                }
                let isUnit = (ch == "h" || ch == "m")
                let beadR = isUnit ? unitR : r
                let beadColor = isUnit ? (dark ? fg.opacity(0.44) : fg.opacity(0.40)) : fg
                let shouldGlow = dark && glow > 0 && !isUnit

                for row in 0..<7 {
                    let bits = glyph[row]
                    for col in 0..<5 {
                        let on = (bits & (1 << (4 - col))) != 0
                        let cx = x + CGFloat(col) * step + step / 2
                        let cy = pad + CGFloat(row) * step + step / 2
                        if on {
                            if shouldGlow {
                                let gr = beadR * 1.75
                                ctx.fill(
                                    Path(ellipseIn: CGRect(x: cx - gr, y: cy - gr, width: gr * 2, height: gr * 2)),
                                    with: .radialGradient(
                                        Gradient(colors: [fg.opacity(0.24), .clear]),
                                        center: CGPoint(x: cx, y: cy),
                                        startRadius: beadR * 0.3,
                                        endRadius: gr
                                    )
                                )
                            }
                            let rect = CGRect(x: cx - beadR, y: cy - beadR, width: beadR * 2, height: beadR * 2)
                            ctx.fill(Path(ellipseIn: rect), with: .color(beadColor))
                        } else if !isUnit {
                            let grect = CGRect(x: cx - ghostR, y: cy - ghostR, width: ghostR * 2, height: ghostR * 2)
                            ctx.fill(Path(ellipseIn: grect), with: .color(ghostColor))
                        }
                    }
                }
                x += digitW
            }
        }
        .frame(width: w + pad * 2, height: h + pad * 2)
    }
}

/// Geometric hairline duration display matching `.hairline` timer font.
private struct HairlineDurationRow: View {
    var minutes: Int
    var height: CGFloat
    var accent: Color
    var t: Theme

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            if minutes >= 60 {
                VectorClockCanvas(
                    clockString: "\(minutes / 60)",
                    prefix: nil,
                    height: height,
                    accent: accent,
                    style: .hairline,
                    fg: t.fg,
                    dim: t.dim,
                    dark: t.dark,
                    glow: t.glow
                )
                Text("h")
                    .font(.system(size: height * 0.52, weight: .ultraLight, design: .rounded))
                    .foregroundStyle(t.dim)
                    .padding(.trailing, 4)
                VectorClockCanvas(
                    clockString: String(format: "%02d", minutes % 60),
                    prefix: nil,
                    height: height,
                    accent: accent,
                    style: .hairline,
                    fg: t.fg,
                    dim: t.dim,
                    dark: t.dark,
                    glow: t.glow
                )
                Text("m")
                    .font(.system(size: height * 0.52, weight: .ultraLight, design: .rounded))
                    .foregroundStyle(t.dim)
            } else {
                VectorClockCanvas(
                    clockString: "\(minutes)",
                    prefix: nil,
                    height: height,
                    accent: accent,
                    style: .hairline,
                    fg: t.fg,
                    dim: t.dim,
                    dark: t.dark,
                    glow: t.glow
                )
                Text("min")
                    .font(.system(size: height * 0.48, weight: .ultraLight, design: .rounded))
                    .foregroundStyle(t.dim)
            }
        }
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
    /// When true, blends softly into the glass background until `revealed` becomes true on hover.
    var ghostSynced = false
    var revealed = true
    @Environment(\.theme) private var t

    private var active: Bool { !ghostSynced || revealed || t.highContrast }

    var body: some View {
        HStack(spacing: 7) {
            if let dot {
                Circle().fill(dot).frame(width: 7, height: 7)
                    .opacity(active ? 1 : 0.30)
                    .shadow(color: active && t.glow > 0 ? dot : .clear, radius: 4)
            }
            if let trend {
                Triangle().fill(trend >= 0 ? t.brk : t.focus)
                    .frame(width: 9, height: 6.5).rotationEffect(.degrees(trend >= 0 ? 0 : 180))
            }
            Text(text).font(.system(size: 12.5, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .foregroundStyle(active ? t.fg : t.fg.opacity(t.dark ? 0.24 : 0.22))
        .padding(.horizontal, 13).padding(.vertical, 5.5)
        .background(
            active ? t.bentoBg : Color.white.opacity(t.dark ? 0.02 : 0.14),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(
                active ? t.rim2 : Color.white.opacity(t.dark ? 0.07 : 0.34),
                lineWidth: t.highContrast ? 1.5 : 1
            )
        )
    }
}

/// Direction B Pure Crystal Single-Slab Glass modifier: ultra-translucent glass sheet with subtle
/// accent glow and crisp top specular rim, letting the full-screen blurred desktop shine through.
struct CrystalGlassCard: ViewModifier {
    var glow: Color
    var radius: CGFloat = 38
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceTransparency) private var reduce

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(radius, 38), style: .continuous)
        content
            .background {
                ZStack {
                    if reduce || t.highContrast {
                        t.shellTop
                    } else {
                        LinearGradient(
                            colors: t.dark
                                ? [Color.white.opacity(0.085), Color.white.opacity(0.025)]
                                : [Color.white.opacity(0.52), Color.white.opacity(0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        if t.glow > 0 {
                            EllipticalGradient(
                                colors: [glow.opacity(t.dark ? 0.14 : 0.12), .clear],
                                center: UnitPoint(x: 0.5, y: 0.48),
                                startRadiusFraction: 0,
                                endRadiusFraction: 0.55
                            )
                        }
                    }
                }
                .clipShape(shape)
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: t.dark
                            ? [Color.white.opacity(0.25), Color.white.opacity(0.14), Color.white.opacity(0.09)]
                            : [Color.white.opacity(0.95), Color.white.opacity(0.74), Color.white.opacity(0.62)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: t.highContrast ? 2 : 1
                )
            )
            .shadow(color: .black.opacity(t.dark ? 0.42 : 0.10), radius: t.dark ? 28 : 22, y: 12)
    }
}

extension View {
    func crystalGlassCard(glow: Color, radius: CGFloat = 38) -> some View {
        modifier(CrystalGlassCard(glow: glow, radius: radius))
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

// MARK: - Controls for Settings & History (1A Precision OLED × Crystal Glass)

/// Matte-luminous 1A OLED glass switch: translucent tinted track + crisp flat LED thumb (zero glossy 3D bubble).
struct ThemeSwitch: ToggleStyle {
    var accent: Color? = nil
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let color = accent ?? t.controlColor
        HStack(spacing: 12) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            Button { configuration.isOn.toggle() } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(
                            on
                                ? color.opacity(t.dark ? 0.24 : 0.22)
                                : (t.dark ? Color.white.opacity(0.055) : Color(hex: 0x141A24, 0.085))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                on
                                    ? color.opacity(t.dark ? 0.58 : 0.56)
                                    : (t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.84)),
                                lineWidth: t.highContrast ? 1.5 : 1
                            )
                        )
                        .shadow(color: on && t.dark && t.glow > 0 ? color.opacity(0.32) : .clear, radius: 6)

                    Circle()
                        .fill(
                            on
                                ? (t.dark ? Color(hex: 0xF4F7FB) : color)
                                : (t.dark ? Color.white.opacity(0.42) : Color(hex: 0x151821, 0.36))
                        )
                        .frame(width: 16, height: 16)
                        .shadow(color: on && t.dark && t.glow > 0 ? color.opacity(0.45) : .clear, radius: 3)
                        .padding(3)
                }
                .frame(width: 40, height: 22)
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

/// 1A segmented crystal chip track: selected tab uses crisp translucent coral glass glow.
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
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .allowsTightening(true)
                        .padding(.horizontal, 11).padding(.vertical, 4.5)
                        .foregroundStyle(selected ? t.ctaInk(for: t.controlColor) : t.muted)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(t.controlColor.opacity(t.dark ? 0.22 : 0.18))
                                    .overlay(
                                        Capsule().strokeBorder(
                                            t.controlColor.opacity(t.dark ? 0.54 : 0.52),
                                            lineWidth: 1
                                        )
                                    )
                                    .shadow(color: t.controlColor.opacity(t.dark && t.glow > 0 ? 0.28 : 0), radius: 6)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2.5)
        .background(
            t.highContrast
                ? t.bentoBg
                : (t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38)),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(
                t.highContrast
                    ? t.fg
                    : (t.dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86)),
                lineWidth: t.highContrast ? 1.5 : 1
            )
        )
    }
}

/// 1A Precision OLED Dot-Matrix slider: flat-luminous LED dots + outer Halo ring on active value.
struct DotStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int
    var unit: String
    var accent: Color? = nil
    @Environment(\.theme) private var t
    @Environment(\.liveWindowBlur) private var liveWindowBlur

    private var count: Int { (range.upperBound - range.lowerBound) / step + 1 }
    private var index: Int { (value - range.lowerBound) / step }

    var body: some View {
        let baseAccent = accent ?? t.controlColor
        let isEmerald = accent == t.brk
        let peakFill: Color = isEmerald
            ? (t.dark ? t.brkMist : Color(hex: 0x2FA56F))
            : (t.dark ? t.focusMist : Color(hex: 0xDE5D49))
        let ringColor: Color = isEmerald
            ? (t.dark ? t.brkMist : Color(hex: 0x258B5D))
            : (t.dark ? t.focusMist : Color(hex: 0xD45642))
        let socketColor = t.highContrast
            ? t.track
            : (t.dark ? Color.white.opacity(0.08) : Color(hex: 0x141A24, 0.09))

        let content = HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                let cur = i == index
                let lit = i < index
                let dotSize: CGFloat = cur ? 7.8 : (lit ? 6.4 : 4.8)
                ZStack {
                    if cur {
                        if t.dark && t.glow > 0 && !t.highContrast {
                            Circle()
                                .fill(baseAccent.opacity(0.28))
                                .frame(width: 14, height: 14)
                                .blur(radius: 2.5)
                        }
                        Circle()
                            .strokeBorder(ringColor.opacity(t.dark ? 0.68 : 0.78), lineWidth: 0.95)
                            .frame(width: 12.2, height: 12.2)
                    }
                    Circle()
                        .fill(cur ? peakFill : (lit ? baseAccent.opacity(t.dark ? 0.82 : 0.78) : socketColor))
                        .frame(width: dotSize, height: dotSize)
                }
                .frame(width: 12.5, height: 22)
                .contentShape(Rectangle())
                .onTapGesture { value = range.lowerBound + i * step }
            }
            Num.value("\(value)", unit: " \(unit)", dim: t.dim)
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .frame(minWidth: 58, alignment: .trailing)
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
                    accent: baseAccent,
                    onDecrement: { value = max(range.upperBound == range.lowerBound ? value : range.lowerBound, value - step) },
                    onIncrement: { value = min(range.upperBound, value + step) }
                ))
        } else {
            content
        }
    }
}

private struct DotStepperFocusModifier: ViewModifier {
    var accent: Color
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
                        .fill(accent.opacity(t.dark ? 0.13 : 0.09))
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
                        .shadow(color: t.glow > 0 ? accent.opacity(t.dark ? 0.34 : 0.24) : .clear, radius: 9)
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

/// Small uppercase heading with a 1A precision micro-dot over each group in Settings.
struct GroupHeading: View {
    var text: String
    var mint = false
    @Environment(\.theme) private var t
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(mint ? t.brk : t.focus)
                .frame(width: 4.5, height: 4.5)
                .opacity(0.88)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(t.muted)
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }
}

/// 1A translucent crystal glass well matching `HistoryVizBox`.
struct Well<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(spacing: 0) { content }
            .background(
                t.highContrast
                    ? t.wellBg
                    : (t.dark ? Color.white.opacity(0.042) : Color.white.opacity(0.38)),
                in: shape
            )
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

struct WellRow<Content: View>: View {
    var divider = true
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t
    var body: some View {
        VStack(spacing: 0) {
            if divider {
                Rectangle()
                    .fill(t.dark ? Color.white.opacity(0.075) : Color(hex: 0x141A24, 0.08))
                    .frame(height: 1)
                    .padding(.leading, 14)
            }
            content.padding(.horizontal, 14).padding(.vertical, 10)
        }
    }
}
