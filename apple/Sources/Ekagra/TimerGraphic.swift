import EkagraCore
import SwiftUI

// The seven ways of drawing the time left. Each takes the fraction of the interval still to go
// (1 = just started, 0 = done) and draws with the theme's colours.

extension TimerStyle {
    /// Ring, dial, halo, and syncRing put the clock inside the drawing; the others draw a graphic under it.
    var overlays: Bool { self == .ring || self == .dial || self == .halo || self == .syncRing }

    var stripHeight: CGFloat {
        switch self {
        case .dots: return 92
        case .bar: return 34
        case .quietDots: return 26
        case .leaves: return 84
        case .blocks: return 26
        case .hourglass: return 118
        case .spheres: return 96
        case .ring, .dial, .syncRing: return 196
        case .halo: return 212
        }
    }

    /// A low strip version for the drop-down menu's header.
    var strip: TimerStyle {
        switch self {
        case .ring, .dial, .halo, .syncRing, .hourglass: return .bar
        default: return self
        }
    }

    /// Quantization steps used to skip redundant Canvas redraws when visual output hasn't changed.
    var quantizationSteps: Int {
        switch self {
        case .quietDots, .blocks: return 50
        case .spheres: return 60
        case .leaves: return 90
        case .dots, .hourglass: return 120
        case .dial, .halo: return 200
        case .ring, .syncRing, .bar: return 360
        }
    }
}

/// The clock and the theme's drawing of the time left, laid out for the theme's timer style.
struct TimerBlock: View {
    var fraction: Double
    var accent: Color
    var seconds: TimeInterval
    var clockSize: CGFloat
    var scale: CGFloat = 1
    @Environment(\.theme) private var t

    var body: some View {
        if t.timer.overlays {
            let box = (t.timer == .halo ? 212 : 196) * scale
            let factor: CGFloat = switch t.timer {
            case .dial: 0.50
            case .halo: 0.58
            case .syncRing: 0.68
            default: 0.72
            }
            ZStack {
                TimerGraphic(style: t.timer, fraction: fraction, accent: accent)
                    .equatable()
                    .frame(width: box, height: box)
                ClockText(seconds: seconds, size: clockSize * factor, accent: accent)
            }
        } else {
            VStack(spacing: t.timer == .hourglass ? 10 : 14) {
                ClockText(seconds: seconds, size: clockSize, accent: accent)
                TimerGraphic(style: t.timer, fraction: fraction, accent: accent)
                    .equatable()
                    .frame(height: t.timer.stripHeight * scale)
            }
        }
    }
}

struct TimerGraphic: View, Equatable {
    var style: TimerStyle
    var fraction: Double
    var accent: Color
    var small = false
    @Environment(\.theme) private var t

    private var clampedFraction: Double { min(1, max(0, fraction.isFinite ? fraction : 0)) }
    private var quantizedStep: Int { Int((clampedFraction * Double(style.quantizationSteps)).rounded()) }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style && lhs.small == rhs.small && lhs.accent == rhs.accent && lhs.quantizedStep == rhs.quantizedStep
    }

    var body: some View {
        let draw = TimerDraw(t: t, accent: accent, f: clampedFraction, small: small)
        if style == .ring, t.porcelain {
            ZStack {
                PorcelainRingBackdrop(dark: t.dark, raisedTop: t.raisedTop, raisedBottom: t.raisedBottom,
                                      rim2: t.rim2, well: t.well, shadow: Porcelain.shadow(t))
                    .equatable()
                Canvas { ctx, size in draw.porcelainRingArc(&ctx, size) }
            }
            .accessibilityHidden(true)
        } else {
            Canvas { ctx, size in draw.draw(style, &ctx, size) }
                .accessibilityHidden(true)
        }
    }
}

/// Static centre disc and blurred groove for Porcelain's ring timer, isolated so clock ticks
/// never recompute its shadow or boolean-subtracted groove blur.
private struct PorcelainRingBackdrop: View, Equatable {
    var dark: Bool
    var raisedTop: Color
    var raisedBottom: Color
    var rim2: Color
    var well: Color
    var shadow: Color

    var body: some View {
        Canvas { c, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let lw = max(12, min(size.width, size.height) * 0.075)
            let r = min(size.width, size.height) / 2 - lw / 2 - 6
            func ringPath(_ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }

            // raised centre disc
            let discR = r - lw * 0.95
            c.drawLayer { l in
                l.addFilter(.shadow(color: shadow.opacity(dark ? 0.55 : 0.16), radius: 9, x: 0, y: 6))
                l.fill(ringPath(discR), with: .linearGradient(Gradient(colors: [raisedTop, raisedBottom]),
                                                             startPoint: CGPoint(x: center.x, y: center.y - discR),
                                                             endPoint: CGPoint(x: center.x, y: center.y + discR)))
            }
            c.stroke(ringPath(discR - 1), with: .linearGradient(Gradient(colors: [.white.opacity(dark ? 0.16 : 1), .white.opacity(0)]),
                                                                 startPoint: CGPoint(x: center.x, y: center.y - discR),
                                                                 endPoint: CGPoint(x: center.x, y: center.y + discR * 0.2)), lineWidth: 1)
            c.stroke(ringPath(discR), with: .color(rim2.opacity(0.3)), lineWidth: 0.6)

            // groove
            c.stroke(ringPath(r), with: .color(well), lineWidth: lw)
            c.drawLayer { l in
                l.clip(to: ringPath(r + lw / 2).subtracting(ringPath(r - lw / 2)))
                l.addFilter(.blur(radius: 2.5))
                l.stroke(ringPath(r - lw / 2 + 1), with: .color(shadow.opacity(dark ? 0.7 : 0.18)), lineWidth: 3)
                l.stroke(ringPath(r + lw / 2 - 1), with: .color(shadow.opacity(dark ? 0.5 : 0.1)), lineWidth: 3)
            }
            c.stroke(ringPath(r + lw / 2 + 0.5), with: .color(.white.opacity(dark ? 0.08 : 0.95)), lineWidth: 1)
        }
    }
}

struct TimerDraw {
    var t: Theme
    var accent: Color
    var f: Double
    var small: Bool

    func draw(_ s: TimerStyle, _ c: inout GraphicsContext, _ size: CGSize) {
        switch s {
        case .dots: dots(&c, size)
        case .ring: ring(&c, size)
        case .halo: halo(&c, size)
        case .syncRing: syncRing(&c, size)
        case .hourglass: hourglass(&c, size)
        case .spheres: spheres(&c, size)
        case .bar: bar(&c, size)
        case .quietDots: quietDots(&c, size)
        case .leaves: leaves(&c, size)
        case .dial: dial(&c, size)
        case .blocks: blocks(&c, size)
        }
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    /// Draws `body` with a soft glow in the accent colour (skipped on themes without glow).
    private func glowing(_ c: inout GraphicsContext, radius: CGFloat = 4, _ body: (inout GraphicsContext) -> Void) {
        if t.glow > 0 {
            c.drawLayer { l in
                l.addFilter(.shadow(color: accent.opacity(0.8), radius: radius))
                body(&l)
            }
        } else {
            body(&c)
        }
    }

    /// Stable texture so the field shimmers instead of looking printed.
    static func noise(_ c: Int, _ r: Int) -> Double {
        let x = sin(Double(c) * 12.9898 + Double(r) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    // Columns of dots: lit columns are the time left; the two at the edge glow.
    // Dots are batched into opacity buckets so Canvas issues ~12 fills instead of 350-550 per frame.
    private func dots(_ c: inout GraphicsContext, _ size: CGSize) {
        let g: CGFloat = small ? 7 : 9, r: CGFloat = small ? 1.3 : 1.6
        let cols = max(1, Int((size.width - r * 2) / g) + 1), rows = max(1, Int((size.height - r * 2) / g) + 1)
        let ox = (size.width - CGFloat(cols - 1) * g) / 2, oy = (size.height - CGFloat(rows - 1) * g) / 2
        let edge = Int((Double(cols) * f).rounded())
        var rim = Path()
        var litDim = Path()
        var litBuckets = Array(repeating: Path(), count: 8)
        var trackBuckets = Array(repeating: Path(), count: 4)
        let d = r * 2
        for i in 0..<cols {
            let x = ox + CGFloat(i) * g - r
            for j in 0..<rows {
                let rect = CGRect(x: x, y: oy + CGFloat(j) * g - r, width: d, height: d)
                if i < edge && i >= edge - 2 { rim.addEllipse(in: rect); continue }
                let n = Self.noise(i, j)
                if i < edge {
                    if n <= 0.12 {
                        litDim.addEllipse(in: rect)
                    } else {
                        let fade = rows > 2 ? 0.55 + 0.45 * Double(j) / Double(rows - 1) : 1
                        let b = min(7, max(0, Int(((fade - 0.55) / 0.45 * 7).rounded())))
                        litBuckets[b].addEllipse(in: rect)
                    }
                } else {
                    let b = min(3, max(0, Int((n * 3).rounded())))
                    trackBuckets[b].addEllipse(in: rect)
                }
            }
        }
        if !litDim.isEmpty { c.fill(litDim, with: .color(t.fg.opacity(0.3))) }
        for b in 0..<litBuckets.count where !litBuckets[b].isEmpty {
            let fade = 0.55 + 0.45 * Double(b) / 7.0
            c.fill(litBuckets[b], with: .color(t.fg.opacity(0.92 * fade)))
        }
        for b in 0..<trackBuckets.count where !trackBuckets[b].isEmpty {
            let alpha = 0.7 + 0.3 * Double(b) / 3.0
            c.fill(trackBuckets[b], with: .color(t.track.opacity(alpha)))
        }
        glowing(&c) { $0.fill(rim, with: .color(accent)) }
    }

    // A ring like the system's timers: the arc is the time left.
    private func ring(_ c: inout GraphicsContext, _ size: CGSize) {
        if t.porcelain { porcelainRing(&c, size); return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = min(size.width, size.height) / 2 - 8
        let lw = max(6, r * 0.075)
        let trackPath = Path { $0.addArc(center: center, radius: r, startAngle: .zero, endAngle: .degrees(360), clockwise: false) }
        c.stroke(trackPath, with: .color(t.track), style: StrokeStyle(lineWidth: lw))
        if t.studioGlass {
            c.stroke(trackPath, with: .color(.white.opacity(t.dark ? 0.16 : 0.65)), style: StrokeStyle(lineWidth: 0.9))
        }
        guard f > 0 else { return }
        let end = Angle.degrees(-90 + 360 * f)
        let arc = Path { $0.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: end, clockwise: false) }
        glowing(&c, radius: t.studioGlass ? 7 : 5) { $0.stroke(arc, with: .color(accent), style: StrokeStyle(lineWidth: lw, lineCap: .round)) }
        if t.studioGlass {
            c.stroke(arc, with: .color(.white.opacity(t.dark ? 0.34 : 0.45)), style: StrokeStyle(lineWidth: lw * 0.34, lineCap: .round))
            let kp = CGPoint(x: center.x + cos(end.radians) * r, y: center.y + sin(end.radians) * r)
            let kr = lw * 0.58
            c.fill(circle(kp.x, kp.y, kr), with: .color(.white.opacity(0.95)))
        }
    }

    // A 25-mark watch dial; the lit marks and arc are the time left.
    private func dial(_ c: inout GraphicsContext, _ size: CGSize) {
        let cx = size.width / 2, cy = size.height / 2 + 6, r = min(size.width, size.height) / 2 - 10
        let a0 = Double.pi * 0.75, sweep = Double.pi * 1.5, n = 25
        var lit = Path(), unlit = Path()
        for i in 0...n {
            let a = a0 + sweep * Double(i) / Double(n)
            let major = i % 5 == 0
            let r1 = r - (major ? 14 : 8)
            var p = Path()
            p.move(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
            p.addLine(to: CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
            let stroked = p.strokedPath(StrokeStyle(lineWidth: major ? 2.4 : 1.4, lineCap: .round))
            if Double(i) / Double(n) <= f { lit.addPath(stroked) } else { unlit.addPath(stroked) }
        }
        c.fill(unlit, with: .color(t.track))
        let arc = Path { $0.addArc(center: CGPoint(x: cx, y: cy), radius: r - 22, startAngle: .radians(a0), endAngle: .radians(a0 + sweep * f), clockwise: false) }
        glowing(&c, radius: 5) {
            $0.fill(lit, with: .color(accent))
            if f > 0 { $0.stroke(arc, with: .color(accent), style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
        }
    }

    // A thin bar on a 25-mark scale.
    /// Porcelain: dynamic pastel arc and glass tip orb (the static centre disc and groove live in `PorcelainRingBackdrop`).
    func porcelainRingArc(_ c: inout GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let lw = max(12, min(size.width, size.height) * 0.075)
        let r = min(size.width, size.height) / 2 - lw / 2 - 6

        guard f > 0 else { return }
        let end = Angle.degrees(-90 + 360 * f)
        let arc = Path { $0.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: end, clockwise: false) }
        c.drawLayer { l in
            l.addFilter(.shadow(color: accent.opacity(t.dark ? 0.22 : 0.3), radius: 6, x: 0, y: 3))
            l.stroke(arc, with: .linearGradient(Gradient(colors: [Porcelain.mix(accent, t.dark ? .black : .white, t.dark ? 0.3 : 0.7),
                                                                  Porcelain.mix(accent, t.dark ? .black : .white, t.dark ? 0.22 : 0.25)]),
                                                startPoint: CGPoint(x: center.x - r, y: center.y - r),
                                                endPoint: CGPoint(x: center.x + r, y: center.y + r)),
                     style: StrokeStyle(lineWidth: lw * 0.5, lineCap: .round))
        }
        c.stroke(arc, with: .color(.white.opacity(t.dark ? 0.12 : 0.45)), style: StrokeStyle(lineWidth: 1, lineCap: .round))

        // glass orb at the tip
        let kr = lw * 0.62
        let kp = CGPoint(x: center.x + cos(end.radians) * r, y: center.y + sin(end.radians) * r)
        c.drawLayer { l in
            l.addFilter(.shadow(color: accent.opacity(0.4), radius: 5, x: 0, y: 2))
            l.fill(circle(kp.x, kp.y, kr), with: .radialGradient(Gradient(colors: [t.dark ? Color(hex: 0x3A414B) : .white,
                                                                                      accent.opacity(t.dark ? 0.5 : 0.3)]),
                                                                  center: kp, startRadius: 0, endRadius: kr))
        }
        c.fill(Path(ellipseIn: CGRect(x: kp.x - kr * 0.6, y: kp.y - kr * 0.85, width: kr * 1.2, height: kr * 0.8)),
               with: .color(.white.opacity(t.dark ? 0.22 : 0.8)))
        c.stroke(circle(kp.x, kp.y, kr - 0.6), with: .color(Porcelain.mix(accent, .white, 0.35).opacity(0.7)), lineWidth: 1)
    }

    private func porcelainRing(_ c: inout GraphicsContext, _ size: CGSize) {
        porcelainRingArc(&c, size)
    }

    private func bar(_ c: inout GraphicsContext, _ size: CGSize) {
        if t.porcelain { porcelainBar(&c, size); return }
        let w = size.width, y = small ? size.height / 2 : size.height / 2 - 2, n = 25
        if !small {
            for i in 0...n {
                let x = 4 + (w - 8) * CGFloat(i) / CGFloat(n)
                c.stroke(Path { $0.move(to: CGPoint(x: x, y: y + 5)); $0.addLine(to: CGPoint(x: x, y: y + (i % 5 == 0 ? 13 : 9))) },
                         with: .color(t.track), lineWidth: 1)
            }
        }
        c.fill(Path(CGRect(x: 4, y: y - 1, width: w - 8, height: 2)), with: .color(t.track))
        glowing(&c, radius: 3) { $0.fill(Path(roundedRect: CGRect(x: 4, y: y - 2.5, width: (w - 8) * f, height: 5), cornerRadius: 2.5), with: .color(accent)) }
    }

    /// Porcelain: the reference's progress bar, a groove with a pale glossy fill.
    private func porcelainBar(_ c: inout GraphicsContext, _ size: CGSize) {
        let p = Porcelain.palette(t)
        let h: CGFloat = small ? 7 : 10, y = size.height / 2 - h / 2, w = size.width - 8
        let rail = Path(roundedRect: CGRect(x: 4, y: y, width: w, height: h), cornerRadius: h / 2)
        // raised rail: pale, white along the top, a fine grey outline (shot 3's progress bar)
        c.drawLayer { l in
            l.addFilter(.shadow(color: p.shadow.opacity(t.dark ? 0.4 : 0.12), radius: 1.5, y: 1))
            l.fill(rail, with: .linearGradient(Gradient(colors: [p.pillTop, p.railFill]),
                                               startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: y + h)))
        }
        c.stroke(Path(roundedRect: CGRect(x: 4.4, y: y + 0.4, width: w - 0.8, height: h - 0.8), cornerRadius: h / 2 - 0.4),
                 with: .linearGradient(Gradient(colors: [p.railTop, p.railBottom]),
                                       startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: y + h)), lineWidth: 0.8)
        guard f > 0 else { return }
        let fw = max(h, w * f)
        let fill = Path(roundedRect: CGRect(x: 4, y: y, width: fw, height: h), cornerRadius: h / 2)
        // soft glow under the fill
        c.drawLayer { l in
            l.addFilter(.blur(radius: h * 0.6))
            l.fill(Path(roundedRect: CGRect(x: 4, y: y + h * 0.35, width: fw, height: h), cornerRadius: h / 2),
                   with: .color(accent.opacity(t.dark ? 0.35 : 0.45)))
        }
        c.fill(fill, with: .linearGradient(Gradient(colors: [Porcelain.mix(accent, p.orbBase, t.dark ? 0.35 : 0.6), accent]),
                                           startPoint: CGPoint(x: 4, y: y), endPoint: CGPoint(x: 4 + fw, y: y)))
        c.fill(Path(roundedRect: CGRect(x: 4 + h / 2, y: y + 1, width: max(0, fw - h), height: h * 0.32), cornerRadius: h * 0.16),
               with: .color(.white.opacity(t.dark ? 0.22 : 0.65)))
    }

    // One row of dim dots; the last one left glows.
    private func quietDots(_ c: inout GraphicsContext, _ size: CGSize) {
        let n = 25, g = min(11, (size.width - 16) / CGFloat(n)), x0 = (size.width - g * CGFloat(n - 1)) / 2
        let edge = Int((Double(n) * f).rounded())
        for i in 0..<n {
            let rim = i == edge - 1, lit = i < edge
            c.fill(circle(x0 + CGFloat(i) * g, size.height / 2, rim ? 2.8 : 2.2),
                   with: .color(rim ? accent : lit ? t.fg.opacity(0.45) : t.track))
        }
    }

    // A canopy of leaves: spent time falls away and fades.
    private func leaves(_ c: inout GraphicsContext, _ size: CGSize) {
        let g: CGFloat = small ? 9 : 12
        let cols = max(1, Int(size.width / g)), rows = max(1, Int(size.height / g))
        let x0 = (size.width - CGFloat(cols - 1) * g) / 2, edge = Int((Double(cols) * f).rounded())
        let leaf = Path(ellipseIn: CGRect(x: -4.2, y: -1.9, width: 8.4, height: 3.8))
        for i in 0..<cols {
            for j in 0..<rows {
                let lit = i < edge, k = (i * 7 + j * 13) % 5
                var l = c
                l.translateBy(x: x0 + CGFloat(i) * g, y: g / 2 + CGFloat(j) * g + (lit ? 0 : CGFloat(3 + k)))
                l.rotate(by: .radians(Double(k - 2) * 0.45 + (lit ? 0 : 1.2)))
                let color = lit ? (i >= edge - 2 ? accent.opacity(0.95) : t.fg.opacity(0.25 + 0.5 * Double(j) / Double(rows))) : t.track
                l.fill(leaf, with: .color(color))
            }
        }
    }

    // 25 bold blocks, one per minute.
    private func blocks(_ c: inout GraphicsContext, _ size: CGSize) {
        let n = 25, gap: CGFloat = 3, bw = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
        let edge = Int((Double(n) * f).rounded())
        for i in 0..<n {
            let r = CGRect(x: CGFloat(i) * (bw + gap), y: 2, width: bw, height: size.height - 4)
            if i < edge {
                c.fill(Path(r), with: .color(i == edge - 1 ? accent : t.fg))
            } else {
                c.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(t.fg), lineWidth: 1.5)
            }
        }
    }

    // MARK: - New craft timer styles (Halo Dial, Sync Ring, Crystal Hourglass, 3D Spheres)

    /// Radial chromatic tick gauge with smoked inner disc and glowing tip bead (Halo Dial).
    private func halo(_ c: inout GraphicsContext, _ size: CGSize) {
        let cx = size.width / 2, cy = size.height / 2
        let r = min(size.width, size.height) * 0.355
        let ticks = 42
        let startDeg = -215.0, spanDeg = 250.0
        let litCount = Int((Double(ticks) * f).rounded())
        let isBreak = accent == t.brk
        let spectrum: [Color] = isBreak
            ? [Color(hex: 0x5CE0E6), Color(hex: 0x72B8FF), Color(hex: 0xA78BFA), Color(hex: 0xE0A8FF)]
            : [Color(hex: 0xFF9E5E), Color(hex: 0xFF6A4A), Color(hex: 0xC084FC), Color(hex: 0x5CE0E6)]

        for i in 0...ticks {
            let pct = Double(i) / Double(ticks)
            let rad = (startDeg + pct * spanDeg) * .pi / 180
            let major = i % 5 == 0
            let r1 = r + 8
            let r2 = r + (major ? 20 : 14)
            var line = Path()
            line.move(to: CGPoint(x: cx + cos(rad) * r1, y: cy + sin(rad) * r1))
            line.addLine(to: CGPoint(x: cx + cos(rad) * r2, y: cy + sin(rad) * r2))
            let color: Color
            if i <= litCount {
                let idx = min(spectrum.count - 1, Int(pct * Double(spectrum.count)))
                color = spectrum[idx]
            } else {
                color = t.track
            }
            c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: major ? 1.8 : 1.2, lineCap: .round))
        }

        // Smoked inner disc + chromatic rim
        let disc = circle(cx, cy, r)
        let discFill = t.lightText ? Color(hex: 0x0C0F18, 0.72) : Color.white.opacity(0.75)
        c.fill(disc, with: .color(discFill))
        let rimGradient = GraphicsContext.Shading.linearGradient(
            Gradient(colors: spectrum),
            startPoint: CGPoint(x: cx - r, y: cy - r),
            endPoint: CGPoint(x: cx + r, y: cy + r)
        )
        c.drawLayer { l in
            if t.glow > 0 { l.addFilter(.shadow(color: spectrum[1].opacity(0.55), radius: 5)) }
            l.stroke(disc, with: rimGradient, lineWidth: 1.7)
        }

        // Luminous floating tip orb inside the inner disc
        let orbRad = (startDeg + f * spanDeg) * .pi / 180
        let orbR = r - 11
        let ox = cx + cos(orbRad) * orbR, oy = cy + sin(orbRad) * orbR
        c.drawLayer { l in
            l.addFilter(.shadow(color: .white.opacity(0.9), radius: 4))
            l.fill(circle(ox, oy, 3.2), with: .color(t.lightText ? .white : accent))
        }
    }

    /// Razor-thin prismatic spectrum ring (Sync Ring).
    private func syncRing(_ c: inout GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = min(size.width, size.height) * 0.43
        let isBreak = accent == t.brk
        let colors: [Color] = isBreak
            ? [Color(hex: 0x67E8F9), Color(hex: 0x818CF8), Color(hex: 0xF0ABFC), Color(hex: 0x67E8F9)]
            : [Color(hex: 0xFF8C5A), Color(hex: 0xB47CFF), Color(hex: 0x5EEAD4), Color(hex: 0xFF8C5A)]

        let track = Path { $0.addArc(center: center, radius: r, startAngle: .zero, endAngle: .degrees(360), clockwise: false) }
        c.stroke(track, with: .color(t.track), lineWidth: 2.5)
        guard f > 0 else { return }

        let end = Angle.degrees(-90 + 360 * f)
        let arc = Path { $0.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: end, clockwise: false) }
        let conic = GraphicsContext.Shading.conicGradient(Gradient(colors: colors), center: center, angle: .degrees(-90))
        c.drawLayer { l in
            if t.glow > 0 { l.addFilter(.shadow(color: colors[1].opacity(0.65), radius: 7)) }
            l.stroke(arc, with: conic, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
        // Subtle tip spark
        let tx = center.x + cos(end.radians) * r
        let ty = center.y + sin(end.radians) * r
        c.drawLayer { l in
            l.addFilter(.shadow(color: .white.opacity(0.95), radius: 5))
            l.fill(circle(tx, ty, 3), with: .color(.white))
        }
    }

    /// Iridescent crystal glass hourglass with depleting upper sand and rising lower mound.
    private func hourglass(_ c: inout GraphicsContext, _ size: CGSize) {
        let h = size.height
        let w = min(size.width, h * 0.82)
        let ox = (size.width - w) / 2
        let isBreak = accent == t.brk
        let rimColors: [Color] = isBreak
            ? [Color(hex: 0x5CF2FF), Color(hex: 0x5B7BFF), Color(hex: 0xEC6DFF)]
            : [Color(hex: 0x7CE8FF), Color(hex: 0x7C7BFF), Color(hex: 0xFF7B9C)]
        let rimShading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: rimColors),
            startPoint: CGPoint(x: ox, y: 0),
            endPoint: CGPoint(x: ox + w, y: h)
        )
        let sandShading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Color(hex: 0x99F8FF), Color(hex: 0x60A5FA), Color(hex: 0xE879F9)]),
            startPoint: CGPoint(x: ox + w * 0.2, y: h * 0.15),
            endPoint: CGPoint(x: ox + w * 0.8, y: h * 0.92)
        )

        let capH = max(5, h * 0.065)
        let capW = w * 0.72
        let capX = ox + (w - capW) / 2
        c.fill(Path(roundedRect: CGRect(x: capX, y: 2, width: capW, height: capH), cornerRadius: capH / 2), with: rimShading)
        c.fill(Path(roundedRect: CGRect(x: capX, y: h - capH - 2, width: capW, height: capH), cornerRadius: capH / 2), with: rimShading)

        let topY = capH + 2
        let botY = h - capH - 2
        let midY = h * 0.5
        let leftX = ox + w * 0.18
        let rightX = ox + w * 0.82
        let midX = ox + w * 0.5

        var body = Path()
        body.move(to: CGPoint(x: leftX, y: topY))
        body.addLine(to: CGPoint(x: rightX, y: topY))
        body.addCurve(to: CGPoint(x: midX, y: midY),
                      control1: CGPoint(x: rightX, y: topY + (midY - topY) * 0.58),
                      control2: CGPoint(x: midX + w * 0.06, y: midY - h * 0.06))
        body.addCurve(to: CGPoint(x: rightX, y: botY),
                      control1: CGPoint(x: midX + w * 0.06, y: midY + h * 0.06),
                      control2: CGPoint(x: rightX, y: botY - (botY - midY) * 0.58))
        body.addLine(to: CGPoint(x: leftX, y: botY))
        body.addCurve(to: CGPoint(x: midX, y: midY),
                      control1: CGPoint(x: leftX, y: botY - (botY - midY) * 0.58),
                      control2: CGPoint(x: midX - w * 0.06, y: midY + h * 0.06))
        body.addCurve(to: CGPoint(x: leftX, y: topY),
                      control1: CGPoint(x: midX - w * 0.06, y: midY - h * 0.06),
                      control2: CGPoint(x: leftX, y: topY + (midY - topY) * 0.58))
        body.closeSubpath()

        c.fill(body, with: .color(Color(hex: 0x6AA8FF, t.lightText ? 0.12 : 0.16)))

        // Sand inside bulbs clipped to hourglass interior
        c.drawLayer { l in
            l.clip(to: body)
            let topSandH = max(0, (midY - topY - 4) * f)
            if topSandH > 0.5 {
                l.fill(Path(CGRect(x: leftX, y: midY - topSandH, width: rightX - leftX, height: topSandH + 2)), with: sandShading)
            }
            let botSandH = max(3, (botY - midY - 6) * (1 - f))
            var mound = Path()
            mound.move(to: CGPoint(x: leftX - 4, y: botY + 2))
            mound.addLine(to: CGPoint(x: midX, y: botY - botSandH))
            mound.addLine(to: CGPoint(x: rightX + 4, y: botY + 2))
            mound.closeSubpath()
            l.fill(mound, with: sandShading)
        }

        // Luminous falling sand stream while time remains
        if f > 0.01 && f < 0.999 {
            c.drawLayer { l in
                l.addFilter(.shadow(color: Color(hex: 0x8BF7FF, 0.9), radius: 4))
                var stream = Path()
                stream.move(to: CGPoint(x: midX, y: midY))
                stream.addLine(to: CGPoint(x: midX, y: botY - 2))
                l.stroke(stream, with: .color(Color(hex: 0xC6FCFF)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }

        // Crystal rim & specular glass gleam
        c.stroke(body, with: rimShading, lineWidth: 2.0)
        var gleamTop = Path()
        gleamTop.move(to: CGPoint(x: leftX + w * 0.09, y: topY + h * 0.05))
        gleamTop.addQuadCurve(to: CGPoint(x: midX - w * 0.08, y: midY - h * 0.08),
                              control: CGPoint(x: leftX + w * 0.09, y: midY - h * 0.16))
        c.stroke(gleamTop, with: .color(.white.opacity(0.68)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }

    /// Tactile 3D matte spheres nestled in recessed machined sockets.
    private func spheres(_ c: inout GraphicsContext, _ size: CGSize) {
        let cols = small ? 12 : 7
        let rows = small ? 1 : 4
        let total = cols * rows
        let lit = Int((Double(total) * f).rounded())
        let gap: CGFloat = small ? 5 : 8
        let cellW = (size.width - gap * CGFloat(cols - 1) - 16) / CGFloat(cols)
        let cellH = (size.height - gap * CGFloat(rows - 1) - (small ? 4 : 12)) / CGFloat(rows)
        let d = max(8, min(small ? 14 : 20, min(cellW, cellH)))
        let totalW = CGFloat(cols) * d + CGFloat(cols - 1) * gap
        let totalH = CGFloat(rows) * d + CGFloat(rows - 1) * gap
        let x0 = (size.width - totalW) / 2
        let y0 = (size.height - totalH) / 2

        for idx in 0..<total {
            let r = idx / cols
            let col = idx % cols
            let cx = x0 + CGFloat(col) * (d + gap) + d / 2
            let cy = y0 + CGFloat(r) * (d + gap) + d / 2

            // Recessed socket hole
            let socketRect = CGRect(x: cx - d / 2, y: cy - d / 2, width: d, height: d)
            c.fill(Path(ellipseIn: socketRect),
                   with: .color(t.lightText ? Color.black.opacity(0.45) : Color.black.opacity(0.14)))
            c.stroke(Path(ellipseIn: socketRect),
                     with: .color(t.lightText ? Color.white.opacity(0.08) : Color.white.opacity(0.7)), lineWidth: 0.8)

            // 3D sphere bead inside remaining sockets
            if idx < lit {
                let bd = d * 0.78
                let beadRect = CGRect(x: cx - bd / 2, y: cy - bd / 2, width: bd, height: bd)
                let isEdge = idx == lit - 1
                let colors: [Color] = isEdge
                    ? [.white.opacity(0.95), accent, accent.opacity(0.7)]
                    : (t.lightText
                       ? [Color(hex: 0xB8C0CC), Color(hex: 0x626A78), Color(hex: 0x2F343D)]
                       : [.white, Color(hex: 0xD2DBE6), Color(hex: 0x9EACB9)])
                let grad = GraphicsContext.Shading.radialGradient(
                    Gradient(colors: colors),
                    center: CGPoint(x: cx - bd * 0.18, y: cy - bd * 0.22),
                    startRadius: 0,
                    endRadius: bd * 0.72
                )
                if isEdge && t.glow > 0 {
                    c.drawLayer { l in
                        l.addFilter(.shadow(color: accent.opacity(0.75), radius: 5))
                        l.fill(Path(ellipseIn: beadRect), with: grad)
                    }
                } else {
                    c.fill(Path(ellipseIn: beadRect), with: grad)
                }
            }
        }
    }
}

/// The week in History: dots (three columns per day, one dot per 10 minutes) or bars, today in the accent.
/// Adapts to Porcelain's pastel capsules and supports interactive column hover.
struct WeekChart: View {
    var days: [DayStat]
    @Binding var hoveredIndex: Int?
    @Environment(\.theme) private var t

    init(days: [DayStat], hoveredIndex: Binding<Int?> = .constant(nil)) {
        self.days = days
        _hoveredIndex = hoveredIndex
    }

    var body: some View {
        let t = self.t
        let hovered = hoveredIndex
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !days.isEmpty else { return }
                let gw = size.width / CGFloat(days.count)
                let maxMinutes = max(120, days.map(\.minutes).max() ?? 0)
                for (i, d) in days.enumerated() {
                    let isToday = i == days.count - 1
                    let isHot = hovered == i
                    let active = isToday || isHot
                    switch t.chart {
                    case .bars:
                        let bw = min(20, gw * 0.44)
                        let x = CGFloat(i) * gw + (gw - bw) / 2
                        let maxH = size.height - 8
                        let bh = max(d.minutes > 0 ? 6 : 3, maxH * CGFloat(d.minutes) / CGFloat(maxMinutes))
                        if t.porcelain {
                            let track = CGRect(x: x, y: 4, width: bw, height: maxH)
                            ctx.fill(Path(roundedRect: track, cornerRadius: bw / 2), with: .color(t.well))
                            if d.minutes > 0 {
                                let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                                let base = active ? t.focus : t.brk
                                ctx.fill(Path(roundedRect: r, cornerRadius: bw / 2),
                                         with: .linearGradient(Gradient(colors: [Porcelain.mix(base, t.dark ? .black : .white, t.dark ? 0.25 : 0.45), base]),
                                                               startPoint: CGPoint(x: x, y: r.minY), endPoint: CGPoint(x: x, y: r.maxY)))
                            }
                        } else {
                            let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                            let color: Color = isHot ? t.focus : (isToday ? t.focus : t.fg.opacity(d.minutes > 0 ? 0.48 : 0.14))
                            ctx.fill(Path(roundedRect: r, cornerRadius: min(5, bw / 2)), with: .color(color))
                            if t.id == .highContrast, d.minutes > 0 {
                                ctx.stroke(Path(roundedRect: r, cornerRadius: min(5, bw / 2)), with: .color(t.fg), lineWidth: 1.5)
                            }
                        }
                    case .dots:
                        let gap: CGFloat = 9, rad: CGFloat = isHot ? 2.0 : 1.7
                        let rows = max(1, Int(size.height / gap))
                        let lit = min(rows, Int((Double(d.minutes) / 10).rounded(.up)))
                        let x0 = CGFloat(i) * gw + gw / 2 - gap
                        for k in 0..<3 {
                            for row in 0..<rows {
                                let on = (rows - 1 - row) < lit
                                let color = on
                                    ? (active ? t.focus.opacity(0.95) : t.fg.opacity(0.55 + 0.4 * Double(row) / Double(rows)))
                                    : t.track.opacity(isHot ? 1.4 : 1)
                                ctx.fill(Path(ellipseIn: CGRect(x: x0 + CGFloat(k) * gap - rad, y: 6 + CGFloat(row) * gap - rad, width: rad * 2, height: rad * 2)),
                                         with: .color(color))
                            }
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard !days.isEmpty, geo.size.width > 0 else { return }
                    let idx = min(days.count - 1, max(0, Int(loc.x / (geo.size.width / CGFloat(days.count)))))
                    if hoveredIndex != idx { hoveredIndex = idx }
                case .ended:
                    if hoveredIndex != nil { hoveredIndex = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(days.map { "\($0.day.formatted(.dateTime.weekday(.wide))): \($0.minutes) minutes" }.joined(separator: ", "))
    }
}

/// 24-hour activity chart for the Today tab, styled per theme (dots, Porcelain capsules, or crisp bars).
struct TodayHourlyChart: View {
    var hours: [HourStat]
    var currentHour: Int
    @Binding var hoveredHour: Int?
    @Environment(\.theme) private var t

    var body: some View {
        let t = self.t
        let hovered = hoveredHour
        GeometryReader { geo in
            Canvas { ctx, size in
                guard hours.count == 24 else { return }
                let gw = size.width / 24
                let maxMins = max(30, hours.map(\.minutes).max() ?? 0)
                for h in hours {
                    let isNow = h.hour == currentHour
                    let isHot = hovered == h.hour
                    let active = isNow || isHot
                    let cx = (CGFloat(h.hour) + 0.5) * gw
                    if t.chart == .dots {
                        let gap: CGFloat = 7, rad: CGFloat = isHot ? 1.9 : 1.5
                        let rows = max(1, Int((size.height - 8) / gap))
                        let lit = h.minutes > 0 ? max(1, min(rows, Int((Double(h.minutes) / Double(maxMins) * Double(rows)).rounded()))) : 0
                        for row in 0..<rows {
                            let on = (rows - 1 - row) < lit
                            let color: Color = on
                                ? (active ? t.focus : t.fg.opacity(0.65))
                                : t.track.opacity(isNow ? 1.4 : 0.7)
                            ctx.fill(Path(ellipseIn: CGRect(x: cx - rad, y: 4 + CGFloat(row) * gap - rad, width: rad * 2, height: rad * 2)),
                                     with: .color(color))
                        }
                    } else {
                        let bw = max(4, min(10, gw * 0.55))
                        let x = cx - bw / 2
                        let maxH = size.height - 8
                        let bh = h.minutes > 0 ? max(5, maxH * CGFloat(h.minutes) / CGFloat(maxMins)) : (isNow ? 4 : 2)
                        if t.porcelain {
                            ctx.fill(Path(roundedRect: CGRect(x: x, y: 4, width: bw, height: maxH), cornerRadius: bw / 2),
                                     with: .color(t.well))
                            if h.minutes > 0 || isNow {
                                let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                                let base = active ? t.focus : t.brk
                                ctx.fill(Path(roundedRect: r, cornerRadius: bw / 2),
                                         with: .color(h.minutes > 0 ? base : base.opacity(0.35)))
                            }
                        } else {
                            let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                            let color: Color = h.minutes > 0
                                ? (active ? t.focus : t.fg.opacity(0.55))
                                : (isNow ? t.focus.opacity(0.45) : t.track)
                            ctx.fill(Path(roundedRect: r, cornerRadius: min(3, bw / 2)), with: .color(color))
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard geo.size.width > 0 else { return }
                    let idx = min(23, max(0, Int(loc.x / (geo.size.width / 24))))
                    if hoveredHour != idx { hoveredHour = idx }
                case .ended:
                    if hoveredHour != nil { hoveredHour = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Today's focus activity by hour")
    }
}

/// 30-day calendar heatmap for the Month tab, styled natively per theme (glowing dots/cells on dark
/// glass, pastel raised cells on Porcelain, crisp bordered cells on High Contrast, etc.).
struct MonthHeatmap: View {
    var days: [DayStat]
    @Binding var hoveredDay: DayStat?
    @Environment(\.theme) private var t

    private var maxMinutes: Int { max(60, days.map(\.minutes).max() ?? 0) }

    /// Leading empty weekday slots so columns align with Monday…Sunday.
    private var leadingBlanks: Int {
        guard let first = days.first?.day else { return 0 }
        let weekday = Calendar.current.component(.weekday, from: first) // 1 = Sun, 2 = Mon…
        return (weekday + 5) % 7
    }

    var body: some View {
        let headers = ["M", "T", "W", "T", "F", "S", "S"]
        let blanks = leadingBlanks
        let totalSlots = blanks + days.count
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(headers[i])
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(t.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(0..<totalSlots, id: \.self) { slot in
                    if slot < blanks {
                        Color.clear.frame(height: 24)
                    } else {
                        let d = days[slot - blanks]
                        let isToday = slot == totalSlots - 1
                        let isHovered = hoveredDay?.day == d.day
                        cell(for: d, isToday: isToday, isHovered: isHovered)
                            .onHover { inside in
                                if inside { hoveredDay = d } else if hoveredDay?.day == d.day { hoveredDay = nil }
                            }
                    }
                }
            }
            HStack(spacing: 4) {
                Spacer()
                Text("Less").font(.system(size: 10)).foregroundStyle(t.muted)
                ForEach([0.0, 0.25, 0.55, 0.8, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(cellFill(intensity: level))
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(t.id == .highContrast ? t.fg : t.rim2.opacity(0.6), lineWidth: t.id == .highContrast ? 1 : 0.5))
                        .frame(width: 10, height: 10)
                }
                Text("More").font(.system(size: 10)).foregroundStyle(t.muted)
            }
            .padding(.top, 2)
        }
    }

    private func intensity(for minutes: Int) -> Double {
        guard minutes > 0 else { return 0 }
        let ratio = Double(minutes) / Double(maxMinutes)
        if ratio < 0.25 { return 0.3 }
        if ratio < 0.55 { return 0.55 }
        if ratio < 0.80 { return 0.78 }
        return 1.0
    }

    private func cellFill(intensity: Double) -> Color {
        guard intensity > 0 else { return t.porcelain ? t.well : t.track.opacity(0.75) }
        if t.porcelain {
            return Porcelain.mix(t.focus, t.dark ? Color(hex: 0x2A3039) : .white, 1 - (0.35 + 0.65 * intensity))
        }
        return t.focus.opacity(0.24 + 0.76 * intensity)
    }

    private func cell(for d: DayStat, isToday: Bool, isHovered: Bool) -> some View {
        let level = intensity(for: d.minutes)
        let shape = RoundedRectangle(cornerRadius: t.id == .ink || t.id == .highContrast ? 4 : 7, style: .continuous)
        let dayNum = Calendar.current.component(.day, from: d.day)
        return ZStack {
            shape.fill(cellFill(intensity: level))
                .overlay(shape.strokeBorder(isHovered || isToday ? t.fg.opacity(isHovered ? 0.9 : 0.65) : (t.id == .highContrast ? t.fg.opacity(0.5) : t.rim2.opacity(0.5)),
                                            lineWidth: isHovered || isToday ? 1.5 : (t.id == .highContrast ? 1.2 : 0.75)))
                .shadow(color: t.glow > 0 && level > 0.5 ? t.focus.opacity(0.35 * level) : .clear, radius: 5)
            Text("\(dayNum)")
                .font(.system(size: 10, weight: isToday || level >= 0.75 ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(level >= 0.75 && !t.dark && !t.porcelain ? Color.white : (level > 0 ? t.fg : t.muted))
        }
        .frame(height: 24)
        .accessibilityLabel("\(d.day.formatted(.dateTime.month(.abbreviated).day())): \(d.minutes) minutes, \(d.focusCount) focus")
    }
}

/// 6-month trend chart for the All Time tab, styled natively per theme.
struct SixMonthChart: View {
    var months: [MonthStat]
    @Binding var hoveredIndex: Int?
    @Environment(\.theme) private var t

    var body: some View {
        let t = self.t
        let hovered = hoveredIndex
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !months.isEmpty else { return }
                let gw = size.width / CGFloat(months.count)
                let maxMins = max(300, months.map(\.minutes).max() ?? 0)
                for (i, m) in months.enumerated() {
                    let isCurrent = i == months.count - 1
                    let isHot = hovered == i
                    let active = isCurrent || isHot
                    if t.chart == .dots {
                        let gap: CGFloat = 9, rad: CGFloat = isHot ? 2.0 : 1.7
                        let rows = max(1, Int(size.height / gap))
                        let lit = m.minutes > 0 ? max(1, min(rows, Int((Double(m.minutes) / Double(maxMins) * Double(rows)).rounded()))) : 0
                        let x0 = CGFloat(i) * gw + gw / 2 - gap
                        for k in 0..<3 {
                            for row in 0..<rows {
                                let on = (rows - 1 - row) < lit
                                let color = on
                                    ? (active ? t.focus.opacity(0.95) : t.fg.opacity(0.55 + 0.4 * Double(row) / Double(rows)))
                                    : t.track
                                ctx.fill(Path(ellipseIn: CGRect(x: x0 + CGFloat(k) * gap - rad, y: 6 + CGFloat(row) * gap - rad, width: rad * 2, height: rad * 2)),
                                         with: .color(color))
                            }
                        }
                    } else {
                        let bw = min(24, gw * 0.44)
                        let x = CGFloat(i) * gw + (gw - bw) / 2
                        let maxH = size.height - 8
                        let bh = max(m.minutes > 0 ? 6 : 3, maxH * CGFloat(m.minutes) / CGFloat(maxMins))
                        if t.porcelain {
                            ctx.fill(Path(roundedRect: CGRect(x: x, y: 4, width: bw, height: maxH), cornerRadius: bw / 2),
                                     with: .color(t.well))
                            if m.minutes > 0 {
                                let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                                let base = active ? t.focus : t.brk
                                ctx.fill(Path(roundedRect: r, cornerRadius: bw / 2),
                                         with: .linearGradient(Gradient(colors: [Porcelain.mix(base, t.dark ? .black : .white, t.dark ? 0.25 : 0.45), base]),
                                                               startPoint: CGPoint(x: x, y: r.minY), endPoint: CGPoint(x: x, y: r.maxY)))
                            }
                        } else {
                            let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                            let color: Color = active ? t.focus : t.fg.opacity(m.minutes > 0 ? 0.48 : 0.14)
                            ctx.fill(Path(roundedRect: r, cornerRadius: min(6, bw / 2)), with: .color(color))
                            if t.id == .highContrast, m.minutes > 0 {
                                ctx.stroke(Path(roundedRect: r, cornerRadius: min(6, bw / 2)), with: .color(t.fg), lineWidth: 1.5)
                            }
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard !months.isEmpty, geo.size.width > 0 else { return }
                    let idx = min(months.count - 1, max(0, Int(loc.x / (geo.size.width / CGFloat(months.count)))))
                    if hoveredIndex != idx { hoveredIndex = idx }
                case .ended:
                    if hoveredIndex != nil { hoveredIndex = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(months.map { "\($0.month.formatted(.dateTime.month(.wide))): \($0.minutes) minutes" }.joined(separator: ", "))
    }
}
