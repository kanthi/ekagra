import AppKit
import EkagraCore
import SwiftUI

/// Renders and applies selectable macOS Dock / App icons at runtime (`NSApp.applicationIconImage`).
/// `.glassDial` clears the override so macOS uses the compiled Liquid Glass `Assets.car` icon stack.
@MainActor
enum AppIconRenderer {
    private static var cache: [AppIconStyle: NSImage] = [:]

    static func apply(_ style: AppIconStyle) {
        if style == .glassDial {
            NSApp.applicationIconImage = nil
            return
        }
        if let cached = cache[style] {
            NSApp.applicationIconImage = cached
            return
        }
        // macOS Dock icons sit inside a ~10% transparent margin around the squircle.
        let canvas = ZStack {
            Color.clear
            AppIconArtwork(style: style)
                .frame(width: 212, height: 212)
                .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
        }
        .frame(width: 256, height: 256)

        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 2
        if let img = renderer.nsImage {
            cache[style] = img
            NSApp.applicationIconImage = img
        }
    }
}

/// Reusable squircle artwork used both in Settings → Look and when rendering the live Dock icon.
struct AppIconArtwork: View {
    var style: AppIconStyle

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let shape = RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
            ZStack {
                switch style {
                case .glassDial: glassDial(s)
                case .meadow: meadow(s)
                case .prismHourglass: prismHourglass(s)
                case .studioSteel: studioSteel(s)
                case .bindu: bindu(s)
                case .porcelainBead: porcelainBead(s)
                }
            }
            .frame(width: s, height: s)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(style == .prismHourglass || style == .bindu ? 0.34 : 0.78),
                                 .white.opacity(0.08),
                                 .black.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(0.8, s * 0.015)
                )
            )
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // 1. Ekagra Liquid Glass Dial
    @ViewBuilder private func glassDial(_ s: CGFloat) -> some View {
        ZStack {
            Color(hex: 0xF3F5F9)
            RadialGradient(colors: [Color(hex: 0xF9BAA4, 0.85), .clear], center: UnitPoint(x: 0.2, y: 0.2), startRadius: 0, endRadius: s * 0.6)
            RadialGradient(colors: [Color(hex: 0xCBE6F7, 0.8), .clear], center: UnitPoint(x: 0.82, y: 0.84), startRadius: 0, endRadius: s * 0.6)
            Circle()
                .fill(.white.opacity(0.68))
                .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: max(0.75, s * 0.014)))
                .frame(width: s * 0.76, height: s * 0.76)
                .shadow(color: Color(hex: 0x6A7A90, 0.16), radius: s * 0.05, y: s * 0.025)
            Circle()
                .trim(from: 0, to: 0.66)
                .stroke(Color(hex: 0xFF6A4A), style: StrokeStyle(lineWidth: s * 0.085, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: s * 0.54, height: s * 0.54)
            Circle()
                .fill(.white)
                .frame(width: s * 0.28, height: s * 0.28)
                .shadow(color: .black.opacity(0.08), radius: s * 0.02, y: s * 0.01)
            Capsule()
                .fill(Color(hex: 0xFF6A4A))
                .frame(width: s * 0.036, height: s * 0.14)
        }
    }

    // 2. Painterly Meadow & Golden Sun (warm artisanal squircle)
    @ViewBuilder private func meadow(_ s: CGFloat) -> some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            c.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .linearGradient(Gradient(colors: [Color(hex: 0xFDFCF4), Color(hex: 0xF5F0DC)]),
                                         startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

            // Warm impasto golden sun
            let sunR = w * 0.145
            let sunC = CGPoint(x: w * 0.5, y: h * 0.30)
            c.drawLayer { l in
                l.addFilter(.shadow(color: Color(hex: 0xE5A11A, 0.28), radius: w * 0.04, y: w * 0.015))
                l.fill(Path(ellipseIn: CGRect(x: sunC.x - sunR, y: sunC.y - sunR, width: sunR * 2, height: sunR * 2)),
                       with: .radialGradient(Gradient(colors: [Color(hex: 0xFFD24D), Color(hex: 0xF2A918)]),
                                             center: CGPoint(x: sunC.x - sunR * 0.25, y: sunC.y - sunR * 0.25),
                                             startRadius: 0, endRadius: sunR * 1.25))
            }
            // Brushstroke arc highlights on sun
            c.stroke(Path { p in
                p.addArc(center: sunC, radius: sunR * 0.65, startAngle: .degrees(200), endAngle: .degrees(330), clockwise: false)
            }, with: .color(Color(hex: 0xFFF2B2, 0.55)), style: StrokeStyle(lineWidth: max(1, w * 0.022), lineCap: .round))

            // Inset rounded meadow window
            let inset = w * 0.12
            let hillBounds = CGRect(x: inset, y: h * 0.42, width: w - inset * 2, height: h - h * 0.42 - inset)
            let hillClip = Path(roundedRect: hillBounds, cornerRadius: w * 0.16)

            // Back sage hill
            var backHill = Path()
            backHill.move(to: CGPoint(x: hillBounds.minX, y: hillBounds.maxY))
            backHill.addLine(to: CGPoint(x: hillBounds.minX, y: h * 0.58))
            backHill.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.64), control: CGPoint(x: w * 0.26, y: h * 0.44))
            backHill.addLine(to: CGPoint(x: hillBounds.maxX, y: h * 0.72))
            backHill.addLine(to: CGPoint(x: hillBounds.maxX, y: hillBounds.maxY))
            backHill.closeSubpath()

            // Foreground deep emerald ridge
            var frontHill = Path()
            frontHill.move(to: CGPoint(x: hillBounds.minX, y: hillBounds.maxY))
            frontHill.addLine(to: CGPoint(x: hillBounds.minX, y: h * 0.78))
            frontHill.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.50), control: CGPoint(x: w * 0.48, y: h * 0.64))
            frontHill.addQuadCurve(to: CGPoint(x: hillBounds.maxX, y: h * 0.64), control: CGPoint(x: w * 0.82, y: h * 0.44))
            frontHill.addLine(to: CGPoint(x: hillBounds.maxX, y: hillBounds.maxY))
            frontHill.closeSubpath()

            c.drawLayer { l in
                l.clip(to: hillClip)
                l.fill(backHill, with: .linearGradient(Gradient(colors: [Color(hex: 0x8CB265), Color(hex: 0x5E8547)]),
                                                       startPoint: CGPoint(x: 0, y: h * 0.48), endPoint: CGPoint(x: 0, y: h * 0.88)))
                l.fill(frontHill, with: .linearGradient(Gradient(colors: [Color(hex: 0x1A6B4A), Color(hex: 0x0A3D29)]),
                                                        startPoint: CGPoint(x: w * 0.65, y: h * 0.45), endPoint: CGPoint(x: w * 0.5, y: h * 0.92)))
                // Tactile impasto ridge strokes
                for i in 0..<4 {
                    let dy = CGFloat(i) * h * 0.065
                    var stroke = Path()
                    stroke.move(to: CGPoint(x: w * 0.28, y: h * 0.76 + dy))
                    stroke.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.62 + dy), control: CGPoint(x: w * 0.56, y: h * 0.66 + dy))
                    l.stroke(stroke, with: .color(.white.opacity(0.11)), style: StrokeStyle(lineWidth: max(0.8, w * 0.018), lineCap: .round))
                }
            }
        }
    }

    // 3. Crystal Prism Hourglass (iridescent cyan/cobalt/magenta glass)
    @ViewBuilder private func prismHourglass(_ s: CGFloat) -> some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            c.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .radialGradient(Gradient(colors: [Color(hex: 0x1E2656), Color(hex: 0x090B1A)]),
                                         center: CGPoint(x: w * 0.5, y: h * 0.44),
                                         startRadius: 0, endRadius: w * 0.72))

            let glassGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color(hex: 0x5CF2FF), Color(hex: 0x627BFF), Color(hex: 0xEC6DFF)]),
                startPoint: CGPoint(x: w * 0.2, y: h * 0.15),
                endPoint: CGPoint(x: w * 0.82, y: h * 0.85)
            )
            let sandGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color(hex: 0x99F8FF), Color(hex: 0x60A5FA), Color(hex: 0xE879F9)]),
                startPoint: CGPoint(x: w * 0.3, y: h * 0.3),
                endPoint: CGPoint(x: w * 0.7, y: h * 0.85)
            )

            // Caps
            let capH = h * 0.075
            c.fill(Path(roundedRect: CGRect(x: w * 0.23, y: h * 0.13, width: w * 0.54, height: capH), cornerRadius: capH / 2), with: glassGrad)
            c.fill(Path(roundedRect: CGRect(x: w * 0.23, y: h * 0.795, width: w * 0.54, height: capH), cornerRadius: capH / 2), with: glassGrad)

            // Hourglass body
            var body = Path()
            body.move(to: CGPoint(x: w * 0.28, y: h * 0.205))
            body.addLine(to: CGPoint(x: w * 0.72, y: h * 0.205))
            body.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.5),
                          control1: CGPoint(x: w * 0.72, y: h * 0.38),
                          control2: CGPoint(x: w * 0.56, y: h * 0.44))
            body.addCurve(to: CGPoint(x: w * 0.72, y: h * 0.795),
                          control1: CGPoint(x: w * 0.56, y: h * 0.56),
                          control2: CGPoint(x: w * 0.72, y: h * 0.62))
            body.addLine(to: CGPoint(x: w * 0.28, y: h * 0.795))
            body.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.5),
                          control1: CGPoint(x: w * 0.28, y: h * 0.62),
                          control2: CGPoint(x: w * 0.44, y: h * 0.56))
            body.addCurve(to: CGPoint(x: w * 0.28, y: h * 0.205),
                          control1: CGPoint(x: w * 0.44, y: h * 0.44),
                          control2: CGPoint(x: w * 0.28, y: h * 0.38))
            body.closeSubpath()

            c.fill(body, with: .color(Color(hex: 0x6AA8FF, 0.18)))

            // Upper & lower sand cones clipped to body
            c.drawLayer { l in
                l.clip(to: body)
                l.fill(Path(CGRect(x: w * 0.25, y: h * 0.33, width: w * 0.5, height: h * 0.17)), with: sandGrad)
                var mound = Path()
                mound.move(to: CGPoint(x: w * 0.26, y: h * 0.80))
                mound.addLine(to: CGPoint(x: w * 0.5, y: h * 0.61))
                mound.addLine(to: CGPoint(x: w * 0.74, y: h * 0.80))
                mound.closeSubpath()
                l.fill(mound, with: sandGrad)
            }

            // Luminous center stream
            c.drawLayer { l in
                l.addFilter(.shadow(color: Color(hex: 0x7CF4FF, 0.9), radius: w * 0.04))
                var stream = Path()
                stream.move(to: CGPoint(x: w * 0.5, y: h * 0.49))
                stream.addLine(to: CGPoint(x: w * 0.5, y: h * 0.76))
                l.stroke(stream, with: .color(Color(hex: 0xB8FBFF)), lineWidth: max(1, w * 0.025))
            }

            c.stroke(body, with: glassGrad, lineWidth: max(1.2, w * 0.03))
            // Specular highlight
            var spec = Path()
            spec.move(to: CGPoint(x: w * 0.34, y: h * 0.25))
            spec.addQuadCurve(to: CGPoint(x: w * 0.44, y: h * 0.44), control: CGPoint(x: w * 0.34, y: h * 0.36))
            c.stroke(spec, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: max(0.8, w * 0.02), lineCap: .round))
        }
    }

    // 4. Brushed Studio Steel (machined aluminum hardware with red focus tag)
    @ViewBuilder private func studioSteel(_ s: CGFloat) -> some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            c.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .linearGradient(Gradient(colors: [Color(hex: 0xE2E6EC), Color(hex: 0xB8C1CB), Color(hex: 0xD2D8E0)]),
                                         startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // Fine brushed grain
            for x in stride(from: CGFloat(0), to: w, by: max(2, w / 28)) {
                c.fill(Path(CGRect(x: x, y: 0, width: 1, height: h)), with: .color(.white.opacity(0.06)))
            }
            // Top machined drawer panel
            let topRect = CGRect(x: w * 0.1, y: h * 0.11, width: w * 0.8, height: h * 0.30)
            let topPath = Path(roundedRect: topRect, cornerRadius: w * 0.09)
            c.fill(topPath, with: .linearGradient(Gradient(colors: [Color(hex: 0xEAEEF3), Color(hex: 0xC8D0D9)]),
                                                  startPoint: CGPoint(x: 0, y: topRect.minY), endPoint: CGPoint(x: 0, y: topRect.maxY)))
            c.stroke(topPath, with: .color(.black.opacity(0.24)), lineWidth: max(0.7, w * 0.014))

            // Recessed center slot
            let slotRect = CGRect(x: w * 0.1, y: h * 0.45, width: w * 0.8, height: h * 0.14)
            c.fill(Path(roundedRect: slotRect, cornerRadius: w * 0.06), with: .color(Color(hex: 0x1A2029)))

            // Bottom machined drawer panel
            let botRect = CGRect(x: w * 0.08, y: h * 0.56, width: w * 0.84, height: h * 0.34)
            let botPath = Path(roundedRect: botRect, cornerRadius: w * 0.10)
            c.drawLayer { l in
                l.addFilter(.shadow(color: .black.opacity(0.25), radius: w * 0.04, y: w * 0.02))
                l.fill(botPath, with: .linearGradient(Gradient(colors: [Color(hex: 0xEDF1F6), Color(hex: 0xBAC3CE)]),
                                                      startPoint: CGPoint(x: 0, y: botRect.minY), endPoint: CGPoint(x: 0, y: botRect.maxY)))
            }
            c.stroke(botPath, with: .color(.black.opacity(0.22)), lineWidth: max(0.7, w * 0.014))

            // Handles & vents
            c.fill(Path(roundedRect: CGRect(x: w * 0.38, y: h * 0.24, width: w * 0.24, height: h * 0.055), cornerRadius: h * 0.028),
                   with: .color(Color(hex: 0x6F7B88)))
            c.fill(Path(roundedRect: CGRect(x: w * 0.38, y: h * 0.70, width: w * 0.24, height: h * 0.055), cornerRadius: h * 0.028),
                   with: .color(Color(hex: 0x6F7B88)))

            // Iconic red focus whistle / studio accent hanging over top edge
            c.drawLayer { l in
                l.addFilter(.shadow(color: .black.opacity(0.32), radius: w * 0.04, y: w * 0.02))
                l.translateBy(x: w * 0.67, y: h * 0.34)
                l.rotate(by: .degrees(16))
                let tag = Path(roundedRect: CGRect(x: -w * 0.09, y: -h * 0.13, width: w * 0.18, height: h * 0.25), cornerRadius: w * 0.06)
                l.fill(tag, with: .linearGradient(Gradient(colors: [Color(hex: 0xFF453A), Color(hex: 0xCC1E14)]),
                                                  startPoint: CGPoint(x: 0, y: -h * 0.13), endPoint: CGPoint(x: 0, y: h * 0.12)))
                l.fill(Path(ellipseIn: CGRect(x: -w * 0.035, y: -h * 0.035, width: w * 0.07, height: w * 0.07)),
                       with: .color(.white.opacity(0.35)))
            }
        }
    }

    // 5. Bindu Obsidian
    @ViewBuilder private func bindu(_ s: CGFloat) -> some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x2A355C), Color(hex: 0x12172A)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: s * 0.75)
            Circle().stroke(.white.opacity(0.28), lineWidth: s * 0.055).frame(width: s * 0.70, height: s * 0.70)
            Circle().stroke(.white.opacity(0.62), lineWidth: s * 0.055).frame(width: s * 0.46, height: s * 0.46)
            Circle()
                .fill(Color(hex: 0xFF6A4A))
                .frame(width: s * 0.22, height: s * 0.22)
                .shadow(color: Color(hex: 0xFF6A4A, 0.7), radius: s * 0.08)
        }
    }

    // 6. Porcelain Bead
    @ViewBuilder private func porcelainBead(_ s: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: [.white, Color(hex: 0xE6ECF2)], startPoint: .top, endPoint: .bottom)
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: 0xF7C8A6), Color(hex: 0xD8C3F5), Color(hex: 0xB8E4F5)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(Capsule().strokeBorder(.white.opacity(0.9), lineWidth: max(0.75, s * 0.015)))
                .frame(width: s * 0.72, height: s * 0.34)
                .shadow(color: Color(hex: 0x7A8EA4, 0.22), radius: s * 0.04, y: s * 0.02)
            Circle()
                .fill(LinearGradient(colors: [.white, Color(hex: 0xEEF2F7)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white, lineWidth: max(0.75, s * 0.015)))
                .frame(width: s * 0.36, height: s * 0.36)
                .shadow(color: Color(hex: 0x5A6E82, 0.22), radius: s * 0.04, y: s * 0.02)
                .offset(x: s * 0.16)
            Circle()
                .fill(Color(hex: 0xFF6A4A))
                .frame(width: s * 0.13, height: s * 0.13)
                .offset(x: s * 0.16)
        }
    }
}
