import AppKit

/// Menu-bar glyphs (M2 — Full Ring + Shrinking 7-Dot Hexagonal LED Cluster):
/// - Idle / ready / after completion: monochrome template full ring with 12-o'clock hand & center dot (no checkmark).
/// - Paused: monochrome template full ring with 2×3 dot-matrix pause bars (crisp white on dark menu bars).
/// - Running Focus: full adaptive outer ring + 7-dot hexagonal coral LED cluster shedding outer dots as time drains.
/// - Running Break: full adaptive outer ring + 7-dot hexagonal emerald LED cluster shedding outer dots as time drains.
/// - Overtime: full adaptive outer ring + 6 coral outer LEDs with an emerald center core dot.
@MainActor
enum Glyph {
    /// Number of discrete LED cluster states (1 center dot + 6 hexagonal petal dots).
    nonisolated static let dotSteps = 7

    enum State: Hashable {
        /// Monochrome clock-dot icon (idle, ready, and after an interval completes).
        case idle
        /// Monochrome 2×3 dot-matrix pause bars inside the full outer circle.
        case paused
        /// Full outer circle + vivid Focus coral 7-dot LED cluster (`step` in `1...7`).
        case focus(step: Int)
        /// Full outer circle + vivid Break emerald 7-dot LED cluster (`step` in `1...7`).
        case rest(step: Int)
        /// Full outer circle + 6 coral outer LEDs with an emerald center core dot.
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
            return min(Glyph.dotSteps, max(1, Int((clamped * Double(Glyph.dotSteps)).rounded())))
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

    /// Adaptive monochrome ink for the always-full outer ring in colored (non-template) states.
    private static func ringInk() -> NSColor {
        isDarkMenuBar
            ? NSColor.white.withAlphaComponent(0.92)
            : NSColor.black.withAlphaComponent(0.86)
    }

    /// Subtle recessed ghost dot for extinguished outer LED sockets.
    private static var ghostDotColor: NSColor {
        isDarkMenuBar
            ? NSColor.white.withAlphaComponent(0.18)
            : NSColor.black.withAlphaComponent(0.16)
    }

    /// Vivid pastel tomato red matching the app window's Focus accent (#E87461), tuned for 18×18 menu-bar clarity.
    private static var focusColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.94, green: 0.44, blue: 0.36, alpha: 1.0)
            : NSColor(srgbRed: 0.89, green: 0.37, blue: 0.29, alpha: 1.0)
    }

    private static var focusHighlightColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.98, green: 0.75, blue: 0.70, alpha: 1.0)
            : NSColor(srgbRed: 0.79, green: 0.28, blue: 0.20, alpha: 1.0)
    }

    /// Vivid pastel emerald green matching the app window's Break accent (#4EB987), tuned for 18×18 menu-bar clarity.
    private static var breakColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.33, green: 0.80, blue: 0.58, alpha: 1.0)
            : NSColor(srgbRed: 0.21, green: 0.62, blue: 0.43, alpha: 1.0)
    }

    private static var breakHighlightColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.71, green: 0.93, blue: 0.83, alpha: 1.0)
            : NSColor(srgbRed: 0.12, green: 0.49, blue: 0.32, alpha: 1.0)
    }

    private static func fullRing(color: NSColor) {
        color.setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.8, y: 1.8, width: 14.4, height: 14.4))
        p.lineWidth = 1.45
        p.stroke()
    }

    private static func fillDot(x: CGFloat, y: CGFloat, radius r: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    /// Draws the 7-dot hexagonal OLED cluster (1 center core + 6 outer petal dots at 60° intervals).
    private static func hexCluster(lit: Int, color: NSColor, highlight: NSColor, centerOverride: NSColor? = nil) {
        let clamped = min(dotSteps, max(1, lit))
        let centerColor = centerOverride ?? (clamped == 1 ? highlight : color)
        let centerR: CGFloat = centerOverride != nil ? 1.45 : (clamped == 1 ? 1.55 : 1.35)
        fillDot(x: 9, y: 9, radius: centerR, color: centerColor)

        let orbitR: CGFloat = 3.65
        for k in 0..<6 {
            let radians = (Double(k) * 60.0 - 90.0) * .pi / 180.0
            let px = 9.0 + cos(radians) * orbitR
            let py = 9.0 + sin(radians) * orbitR
            let isLit = (k + 2) <= clamped
            fillDot(x: px, y: py, radius: isLit ? 1.30 : 0.72, color: isLit ? color : ghostDotColor)
        }
    }

    private static func draw(_ state: State) {
        switch state {
        case .idle:
            // Template image: macOS renders pure white on dark menu bars and black on light menu bars.
            fullRing(color: .black)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 9, y: 4.8))
            p.line(to: NSPoint(x: 9, y: 9))
            p.lineWidth = 1.45
            p.lineCapStyle = .round
            p.stroke()
            fillDot(x: 9, y: 9, radius: 1.2, color: .black)
        case .paused:
            // Template image: crisp white 2×3 dot-matrix pause bars on dark menu bars, black on light menu bars.
            fullRing(color: .black)
            for px in [CGFloat(7.1), CGFloat(10.9)] {
                for py in [CGFloat(6.3), CGFloat(9.0), CGFloat(11.7)] {
                    fillDot(x: px, y: py, radius: 1.05, color: .black)
                }
            }
        case .focus(let step):
            fullRing(color: ringInk())
            hexCluster(lit: step, color: focusColor, highlight: focusHighlightColor)
        case .rest(let step):
            fullRing(color: ringInk())
            hexCluster(lit: step, color: breakColor, highlight: breakHighlightColor)
        case .overtime:
            fullRing(color: ringInk())
            hexCluster(lit: dotSteps, color: focusColor, highlight: focusHighlightColor, centerOverride: breakColor)
        }
    }
}
