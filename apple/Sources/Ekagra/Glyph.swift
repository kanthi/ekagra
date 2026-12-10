import AppKit

/// Menu-bar glyphs (B1 — Bold Pie Dial):
/// - Idle / ready / after completion: bold monochrome template ring with crisp 12-o'clock hand & center dot (no checkmark).
/// - Paused: bold monochrome template ring with thick solid vertical pause bars (crisp white on dark menu bars).
/// - Running Focus: bold adaptive outer ring + vivid solid coral pie wedge sweeping clockwise from 12 o'clock.
/// - Running Break: bold adaptive outer ring + vivid solid emerald pie wedge sweeping clockwise from 12 o'clock.
/// - Overtime: bold adaptive outer ring + solid coral inner disc with a crisp white `+` symbol.
@MainActor
enum Glyph {
    /// Number of discrete pie sweep steps (15° per step for smooth visual sweep and low wake frequency).
    nonisolated static let arcSteps = 24

    enum State: Hashable {
        /// Monochrome bold ring + clock hand & center dot (idle, ready, and after an interval completes).
        case idle
        /// Monochrome bold ring + thick solid vertical pause bars.
        case paused
        /// Bold outer ring + vivid solid Focus coral pie wedge (`step` in `1...arcSteps`).
        case focus(step: Int)
        /// Bold outer ring + vivid solid Break emerald pie wedge (`step` in `1...arcSteps`).
        case rest(step: Int)
        /// Bold outer ring + solid coral inner disc with crisp white `+`.
        case overtime

        static func focus(fraction: Double) -> State { .focus(step: quantize(fraction)) }
        static func rest(fraction: Double) -> State { .rest(step: quantize(fraction)) }

        var isTemplate: Bool {
            switch self {
            case .idle, .paused: return true
            case .focus, .rest, .overtime: return false
            }
        }

        private static func quantize(_ f: Double) -> Int {
            let clamped = f.isFinite ? min(1, max(0, f)) : 0
            return min(Glyph.arcSteps, max(1, Int((clamped * Double(Glyph.arcSteps)).rounded())))
        }
    }

    private static var cache: [State: NSImage] = [:]

    static func image(_ state: State) -> NSImage {
        if let img = cache[state] { return img }
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            draw(state)
            return true
        }
        img.isTemplate = state.isTemplate
        cache[state] = img
        return img
    }

    private static var isDarkMenuBar: Bool {
        NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    /// Adaptive monochrome ink for the always-full bold outer ring in colored (non-template) states.
    private static func ringInk() -> NSColor {
        isDarkMenuBar
            ? NSColor.white.withAlphaComponent(0.95)
            : NSColor.black.withAlphaComponent(0.90)
    }

    /// Punchy Focus coral tuned for instant 18×18 menu-bar visibility.
    private static var focusColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 1.00, green: 0.42, blue: 0.34, alpha: 1.0)
            : NSColor(srgbRed: 0.90, green: 0.30, blue: 0.22, alpha: 1.0)
    }

    /// Punchy Break emerald tuned for instant 18×18 menu-bar visibility.
    private static var breakColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.24, green: 0.82, blue: 0.55, alpha: 1.0)
            : NSColor(srgbRed: 0.12, green: 0.64, blue: 0.40, alpha: 1.0)
    }

    private static func fullRing(color: NSColor) {
        color.setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.8, y: 1.8, width: 14.4, height: 14.4))
        p.lineWidth = 1.65
        p.stroke()
    }

    private static func fillDot(x: CGFloat, y: CGFloat, radius r: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    /// Draws the bold solid filled pie wedge sweeping clockwise from 12 o'clock inside the outer ring.
    private static func filledPie(step: Int, color: NSColor) {
        let pieR: CGFloat = 5.1
        if step >= arcSteps {
            fillDot(x: 9.0, y: 9.0, radius: pieR, color: color)
            return
        }
        let fraction = Double(max(1, step)) / Double(arcSteps)
        let startRad = -CGFloat.pi / 2
        let endRad = startRad + CGFloat(fraction) * 2 * .pi

        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            cg.setFillColor(color.cgColor)
            cg.move(to: CGPoint(x: 9.0, y: 9.0))
            // In flipped AppKit coordinates (y-down), clockwise: false sweeps toward increasing angle (visually clockwise).
            cg.addArc(center: CGPoint(x: 9.0, y: 9.0), radius: pieR, startAngle: startRad, endAngle: endRad, clockwise: false)
            cg.closePath()
            cg.fillPath()
            cg.restoreGState()
        }
    }

    private static func draw(_ state: State) {
        switch state {
        case .idle:
            // Template image: bold full outer ring + crisp 12-o'clock hand & center dot (no checkmark).
            fullRing(color: .black)
            let hand = NSBezierPath()
            hand.move(to: NSPoint(x: 9.0, y: 9.0))
            hand.line(to: NSPoint(x: 9.0, y: 4.65))
            hand.lineWidth = 1.65
            hand.lineCapStyle = .round
            hand.stroke()
            fillDot(x: 9.0, y: 9.0, radius: 1.55, color: .black)
        case .paused:
            // Template image: bold full outer ring + thick solid twin vertical pause bars.
            fullRing(color: .black)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 6.0, y: 5.4, width: 2.1, height: 7.2), xRadius: 0.9, yRadius: 0.9).fill()
            NSBezierPath(roundedRect: NSRect(x: 9.9, y: 5.4, width: 2.1, height: 7.2), xRadius: 0.9, yRadius: 0.9).fill()
        case .focus(let step):
            fullRing(color: ringInk())
            filledPie(step: step, color: focusColor)
        case .rest(let step):
            fullRing(color: ringInk())
            filledPie(step: step, color: breakColor)
        case .overtime:
            fullRing(color: ringInk())
            fillDot(x: 9.0, y: 9.0, radius: 5.1, color: focusColor)
            NSColor.white.setStroke()
            let plus = NSBezierPath()
            plus.move(to: NSPoint(x: 9.0, y: 6.35))
            plus.line(to: NSPoint(x: 9.0, y: 11.65))
            plus.move(to: NSPoint(x: 6.35, y: 9.0))
            plus.line(to: NSPoint(x: 11.65, y: 9.0))
            plus.lineWidth = 1.65
            plus.lineCapStyle = .round
            plus.stroke()
        }
    }
}
