import AppKit

/// Menu-bar template glyphs (see design/menubar). Drawn in code so the focus wedge can shrink smoothly.
enum Glyph {
    enum State: Equatable {
        case idle, focus(Double), rest, paused, done, arc(Double)
    }

    private static var cache: [String: NSImage] = [:]

    static func image(_ state: State) -> NSImage {
        // quantise the fraction so we redraw at most ~60 distinct images
        let key: String
        switch state {
        case .focus(let f): key = "f\(Int((f * 60).rounded()))"
        case .arc(let f): key = "a\(Int((f * 60).rounded()))"
        default: key = "\(state)"
        }
        if let img = cache[key] { return img }
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            draw(state)
            return true
        }
        img.isTemplate = true
        cache[key] = img
        return img
    }

    private static func point(_ r: CGFloat, _ deg: CGFloat) -> NSPoint {
        let t = (deg - 90) * .pi / 180
        return NSPoint(x: 9 + r * cos(t), y: 9 + r * sin(t))
    }

    private static func wedge(_ f: Double, r: CGFloat) {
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

    private static func ring(alpha: CGFloat = 1, width: CGFloat = 1.5) {
        NSColor.black.withAlphaComponent(alpha).setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
        p.lineWidth = width
        p.stroke()
    }

    private static func draw(_ state: State) {
        NSColor.black.setFill()
        NSColor.black.setStroke()
        switch state {
        case .idle:
            ring()
            let p = NSBezierPath(); p.move(to: NSPoint(x: 9, y: 4.6)); p.line(to: NSPoint(x: 9, y: 9)); p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
            NSBezierPath(ovalIn: NSRect(x: 7.9, y: 7.9, width: 2.2, height: 2.2)).fill()
        case .focus(let f):
            ring()
            wedge(f, r: 5.2)
        case .rest:
            let p = NSBezierPath()
            p.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 7.25, startAngle: -90 + 40, endAngle: -90 + 320, clockwise: false)
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
            NSBezierPath(ovalIn: NSRect(x: 6.9, y: 6.9, width: 4.2, height: 4.2)).fill()
        case .paused:
            ring()
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 7, y: 6.2)); p.line(to: NSPoint(x: 7, y: 11.8))
            p.move(to: NSPoint(x: 11, y: 6.2)); p.line(to: NSPoint(x: 11, y: 11.8))
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.stroke()
        case .done:
            ring()
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 6, y: 9.3)); p.line(to: NSPoint(x: 8, y: 11.3)); p.line(to: NSPoint(x: 12, y: 6.9))
            p.lineWidth = 1.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke()
        case .arc(let f):
            ring(alpha: 0.3)
            if f > 0.001 {
                let p = NSBezierPath()
                p.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: 7.25, startAngle: -90, endAngle: -90 + 360 * CGFloat(min(f, 0.9999)), clockwise: false)
                p.lineWidth = 2; p.lineCapStyle = .round; p.stroke()
            }
            wedge(f, r: 3.6)
        }
    }
}
