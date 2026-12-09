import AppKit

/// Menu-bar glyphs (D5 — Dock Icon × 1A OLED Hybrid):
/// - Idle / ready / after completion: monochrome template full bezel ring + 3-dot vertical OLED center pillar (no checkmark).
/// - Paused: monochrome template full bezel ring + 2×3 dot-matrix pause bars (crisp white on dark menu bars).
/// - Running Focus: full adaptive bezel ring + sweeping coral progress arc with luminous tip dot + 3-dot vertical coral center pillar.
/// - Running Break: full adaptive bezel ring + sweeping emerald progress arc with luminous tip dot + 3-dot vertical emerald center pillar.
/// - Overtime: full adaptive bezel ring + full 360° coral inner halo + 3-dot vertical emerald center pillar.
@MainActor
enum Glyph {
    /// Number of discrete arc sweep steps (15° per step for smooth visual sweep and low wake frequency).
    nonisolated static let arcSteps = 24

    enum State: Hashable {
        /// Monochrome full bezel ring + 3-dot vertical pillar (idle, ready, and after an interval completes).
        case idle
        /// Monochrome 2×3 dot-matrix pause bars inside the full outer bezel ring.
        case paused
        /// Full outer bezel + vivid Focus coral sweeping arc + 3-dot vertical coral pillar (`step` in `1...arcSteps`).
        case focus(step: Int)
        /// Full outer bezel + vivid Break emerald sweeping arc + 3-dot vertical emerald pillar (`step` in `1...arcSteps`).
        case rest(step: Int)
        /// Full outer bezel + complete coral inner halo + 3-dot vertical emerald center pillar.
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

    /// Adaptive monochrome ink for the always-full outer bezel ring in colored (non-template) states.
    private static func ringInk() -> NSColor {
        isDarkMenuBar
            ? NSColor.white.withAlphaComponent(0.92)
            : NSColor.black.withAlphaComponent(0.86)
    }

    /// Subtle recessed track behind the sweeping inner progress arc.
    private static var trackColor: NSColor {
        isDarkMenuBar
            ? NSColor.white.withAlphaComponent(0.18)
            : NSColor.black.withAlphaComponent(0.14)
    }

    /// Vivid pastel tomato red matching the app window's Focus accent (#E87461), tuned for 18×18 menu-bar clarity.
    private static var focusColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.94, green: 0.44, blue: 0.36, alpha: 1.0)
            : NSColor(srgbRed: 0.89, green: 0.37, blue: 0.29, alpha: 1.0)
    }

    /// Vivid pastel emerald green matching the app window's Break accent (#4EB987), tuned for 18×18 menu-bar clarity.
    private static var breakColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 0.33, green: 0.80, blue: 0.58, alpha: 1.0)
            : NSColor(srgbRed: 0.21, green: 0.62, blue: 0.43, alpha: 1.0)
    }

    /// Bright tip dot at the leading end of the sweeping arc (echoing the Dock app icon's glowing bead).
    private static var tipDotColor: NSColor {
        isDarkMenuBar
            ? NSColor(srgbRed: 1.0, green: 0.97, blue: 0.95, alpha: 0.96)
            : NSColor.white.withAlphaComponent(0.95)
    }

    private static func fullRing(color: NSColor) {
        color.setStroke()
        let p = NSBezierPath(ovalIn: NSRect(x: 1.8, y: 1.8, width: 14.4, height: 14.4))
        p.lineWidth = 1.25
        p.stroke()
    }

    private static func fillDot(x: CGFloat, y: CGFloat, radius r: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    /// Draws the 3-dot vertical OLED center pillar (the Dock icon's `|` translated to 1A Dot-Matrix).
    private static func centerDotPillar(color: NSColor, radius: CGFloat, spacing: CGFloat) {
        for dy in [-spacing, CGFloat(0), spacing] {
            fillDot(x: 9.0, y: 9.0 + dy, radius: radius, color: color)
        }
    }

    /// Draws the Dock-inspired inner sweeping arc with recessed track, bright tip dot, and 3-dot OLED pillar.
    private static func sweepingDockHybrid(step: Int, color: NSColor) {
        let arcR: CGFloat = 4.8
        let fraction = Double(min(arcSteps, max(1, step))) / Double(arcSteps)

        // Subtle recessed inner track ring
        trackColor.setStroke()
        let track = NSBezierPath(ovalIn: NSRect(x: 9 - arcR, y: 9 - arcR, width: arcR * 2, height: arcR * 2))
        track.lineWidth = 1.35
        track.stroke()

        // Sweeping progress arc starting at 12 o'clock clockwise (flipped coordinates: -π/2 -> +angle)
        let startRad = -CGFloat.pi / 2
        let sweepRad = CGFloat(min(0.996, max(0.04, fraction))) * 2 * .pi
        let endRad = startRad + sweepRad

        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(1.65)
            cg.setLineCap(.round)
            if step >= arcSteps {
                cg.addEllipse(in: CGRect(x: 9 - arcR, y: 9 - arcR, width: arcR * 2, height: arcR * 2))
            } else {
                // In flipped AppKit coordinates (y-down), clockwise: false sweeps toward increasing angles (visually clockwise).
                cg.addArc(center: CGPoint(x: 9, y: 9), radius: arcR, startAngle: startRad, endAngle: endRad, clockwise: false)
            }
            cg.strokePath()
            cg.restoreGState()
        }

        // Signature luminous leading tip bead (matches the Dock app icon's arc tip highlight)
        let tipAngle = step >= arcSteps ? startRad : endRad
        let tipX = 9.0 + cos(tipAngle) * arcR
        let tipY = 9.0 + sin(tipAngle) * arcR
        fillDot(x: tipX, y: tipY, radius: 0.62, color: tipDotColor)

        // 3-dot vertical OLED center pillar
        centerDotPillar(color: color, radius: 0.90, spacing: 2.35)
    }

    private static func draw(_ state: State) {
        switch state {
        case .idle:
            // Template image: full bezel ring + 3-dot vertical OLED pillar (no checkmark after completion).
            fullRing(color: .black)
            centerDotPillar(color: .black, radius: 1.0, spacing: 2.65)
        case .paused:
            // Template image: crisp white 2×3 dot-matrix pause bars on dark menu bars, black on light menu bars.
            fullRing(color: .black)
            for px in [CGFloat(7.05), CGFloat(10.95)] {
                for py in [CGFloat(6.35), CGFloat(9.0), CGFloat(11.65)] {
                    fillDot(x: px, y: py, radius: 1.0, color: .black)
                }
            }
        case .focus(let step):
            fullRing(color: ringInk())
            sweepingDockHybrid(step: step, color: focusColor)
        case .rest(let step):
            fullRing(color: ringInk())
            sweepingDockHybrid(step: step, color: breakColor)
        case .overtime:
            fullRing(color: ringInk())
            let arcR: CGFloat = 4.8
            focusColor.setStroke()
            let halo = NSBezierPath(ovalIn: NSRect(x: 9 - arcR, y: 9 - arcR, width: arcR * 2, height: arcR * 2))
            halo.lineWidth = 1.65
            halo.stroke()
            centerDotPillar(color: breakColor, radius: 0.94, spacing: 2.35)
        }
    }
}
