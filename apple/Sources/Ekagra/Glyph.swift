import AppKit

/// Menu-bar glyphs (see design/menubar). Idle/paused/done are monochrome templates; active focus
/// tints the center in subtle pastel tomato red and active break tints the center in subtle pastel green,
/// while the outer ring adapts dynamically to light and dark menu bars.
@MainActor
enum Glyph {
    enum State: Equatable {
        case idle, focus(Double), rest, paused, done, arc(Double, isBreak: Bool)

        /// Monochrome states use native macOS template rendering; active running states render colored centers.
        var isTemplate: Bool {
            switch self {
            case .idle, .paused, .done: return true
            case .focus, .rest, .arc: return false
            }
        }
    }

    private static var cache: [String: NSImage] = [:]

    static func image(_ state: State) -> NSImage {
        // quantise the fraction so we redraw at most ~60 distinct images per state
        let key: String
        switch state {
        case .focus(let f): key = "f\(Int((min(1, max(0, f)) * 60).rounded()))"
        case .arc(let f, let isBreak): key = "a\(isBreak ? "b" : "f")\(Int((min(1, max(0, f)) * 60).rounded()))"
        default: key = "\(state)"
        }
        if let img = cache[key] { return img }
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            draw(state)
            return true
        }
        img.isTemplate = state.isTemplate
        cache[key] = img
        return img
    }

    private static var isDarkMenuBar: Bool {
        NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    /// Adaptive monochrome ink for the outer ring when `isTemplate == false`.
    private static func ringInk(alpha: CGFloat = 1) -> NSColor {
        let dark = isDarkMenuBar
        let base: NSColor = dark ? .white : .black
        return base.withAlphaComponent((dark ? 0.92 : 0.85) * alpha)
    }

    /// Subtle pastel tomato red for running focus intervals (#E87461 / #F59E8E).
    private static var focusCenterColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.96, green: 0.62, blue: 0.56, alpha: 0.95)
            : NSColor(srgbRed: 0.91, green: 0.45, blue: 0.38, alpha: 0.95)
    }

    /// Subtle pastel green for running break intervals (#4EB987 / #82DBB2).
    private static var breakCenterColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.51, green: 0.86, blue: 0.70, alpha: 0.95)
            : NSColor(srgbRed: 0.31, green: 0.73, blue: 0.53, alpha: 0.95)
    }

    private static func point(_ r: CGFloat, _ deg: CGFloat) -> NSPoint {
        let t = (deg - 90) * .pi / 180
        return NSPoint(x: 9 + r * cos(t), y: 9 + r * sin(t))
    }

    private static func wedge(_ f: Double, r: CGFloat) {
        let f = min(1, max(0, f))
        guard f > 0.001 else { return }
        if f >= 0.999 { NSBezierPath(ovalIn: NSRect(x: 9 - r, y: 9 - r, width: 2 * r, height: 2 * r)).fill(); return }
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 9, y: 9))
        p.line(to: point(r, 0))
        // flipped coordinates: clockwise on screen
        p.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: r, startAngle: -90, endAngle: -90 + 360 * CGFloat(f), clockwise: false)
        p.close()
        p.fill()
    }

    private static func ring(color: NSColor, width: CGFloat = 1.5) {
        color.setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
        p.lineWidth = width
        p.stroke()
    }

    private static func draw(_ state: State) {
        switch state {
        case .idle:
            NSColor.black.setFill()
            ring(color: .black)
            let p = NSBezierPath(); p.move(to: NSPoint(x: 9, y: 4.6)); p.line(to: NSPoint(x: 9, y: 9)); p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
            NSBezierPath(ovalIn: NSRect(x: 7.9, y: 7.9, width: 2.2, height: 2.2)).fill()
        case .focus(let f):
            ring(color: ringInk())
            focusCenterColor.setFill()
            wedge(f, r: 5.2)
        case .rest:
            ringInk().setStroke()
            let p = NSBezierPath()
            p.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 7.25, startAngle: -90 + 40, endAngle: -90 + 320, clockwise: false)
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
            breakCenterColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: 6.2, y: 6.2, width: 5.6, height: 5.6)).fill()
        case .paused:
            ring(color: .black)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 7, y: 6.2)); p.line(to: NSPoint(x: 7, y: 11.8))
            p.move(to: NSPoint(x: 11, y: 6.2)); p.line(to: NSPoint(x: 11, y: 11.8))
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
        case .done:
            ring(color: .black)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 6, y: 9.3)); p.line(to: NSPoint(x: 8, y: 11.3)); p.line(to: NSPoint(x: 12, y: 6.9))
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke()
        case .arc(let f, let isBreak):
            let f = min(1, max(0, f))
            ring(color: ringInk(alpha: 0.3))
            if f > 0.001 {
                ringInk().setStroke()
                let p = NSBezierPath()
                p.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 7.25, startAngle: -90, endAngle: -90 + 360 * CGFloat(min(f, 0.9999)), clockwise: false)
                p.lineWidth = 2; p.lineCapStyle = .round; p.stroke()
            }
            (isBreak ? breakCenterColor : focusCenterColor).setFill()
            wedge(f, r: 3.9)
        }
    }
}
