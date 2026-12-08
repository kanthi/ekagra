import AppKit

/// Menu-bar glyphs: always a full, closed outer circle.
/// - Idle / ready / after completion: original monochrome template clock-dot icon (no checkmark).
/// - Paused: monochrome template pause bars inside the full circle (crisp white on dark menu bars).
/// - Running Focus: full adaptive outer ring + vivid tomato-red center dot shrinking with remaining time.
/// - Running Break: full adaptive outer ring + vivid pastel-green center dot shrinking with remaining time.
@MainActor
enum Glyph {
    /// Number of discrete dot-size steps (3.4 pt radius span = ~0.28 Retina px per step).
    nonisolated static let dotSteps = 24

    enum State: Hashable {
        /// Original monochrome clock-dot icon (idle, ready, and after an interval completes).
        case idle
        /// Monochrome pause bars inside the full outer circle (crisp white on dark menu bars).
        case paused
        /// Full outer circle + vivid Focus red dot sized by remaining fraction.
        case focus(step: Int)
        /// Full outer circle + vivid Break green dot sized by remaining fraction.
        case rest(step: Int)

        static func focus(fraction: Double) -> State { .focus(step: quantize(fraction)) }
        static func rest(fraction: Double) -> State { .rest(step: quantize(fraction)) }

        var isTemplate: Bool {
            switch self {
            case .idle, .paused: return true
            case .focus, .rest: return false
            }
        }

        private static func quantize(_ f: Double) -> Int {
            let clamped = f.isFinite ? min(1, max(0, f)) : 0
            return Int((clamped * Double(Glyph.dotSteps)).rounded())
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
            : NSColor.black.withAlphaComponent(0.85)
    }

    /// Vivid tomato red matching the app window's Focus accent (#E87461), tuned for 18×18 menu-bar clarity.
    private static var focusColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.94, green: 0.44, blue: 0.36, alpha: 1.0)
            : NSColor(srgbRed: 0.91, green: 0.41, blue: 0.33, alpha: 1.0)
    }

    /// Vivid pastel green matching the app window's Break accent (#4EB987), tuned for 18×18 menu-bar clarity.
    private static var breakColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.33, green: 0.80, blue: 0.58, alpha: 1.0)
            : NSColor(srgbRed: 0.27, green: 0.72, blue: 0.51, alpha: 1.0)
    }

    private static func fullRing(color: NSColor) {
        color.setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
        p.lineWidth = 1.5
        p.stroke()
    }

    /// Draws a solid center dot whose radius shrinks from 4.6 pt (full) down to 1.2 pt (near end).
    private static func centerDot(step: Int, color: NSColor) {
        let f = CGFloat(min(dotSteps, max(0, step))) / CGFloat(dotSteps)
        let rMin: CGFloat = 1.2
        let rMax: CGFloat = 4.6
        let r = rMin + (rMax - rMin) * f
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 9 - r, y: 9 - r, width: r * 2, height: r * 2)).fill()
    }

    private static func draw(_ state: State) {
        switch state {
        case .idle:
            // Template image: macOS renders pure white on dark menu bars and black on light menu bars.
            NSColor.black.setFill()
            fullRing(color: .black)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 9, y: 4.6))
            p.line(to: NSPoint(x: 9, y: 9))
            p.lineWidth = 1.5
            p.lineCapStyle = .round
            p.stroke()
            NSBezierPath(ovalIn: NSRect(x: 7.9, y: 7.9, width: 2.2, height: 2.2)).fill()
        case .paused:
            // Template image: crisp white pause bars on dark menu bars, black on light menu bars.
            fullRing(color: .black)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 7.0, y: 6.1))
            p.line(to: NSPoint(x: 7.0, y: 11.9))
            p.move(to: NSPoint(x: 11.0, y: 6.1))
            p.line(to: NSPoint(x: 11.0, y: 11.9))
            p.lineWidth = 1.75
            p.lineCapStyle = .round
            p.stroke()
        case .focus(let step):
            fullRing(color: ringInk())
            centerDot(step: step, color: focusColor)
        case .rest(let step):
            fullRing(color: ringInk())
            centerDot(step: step, color: breakColor)
        }
    }
}
