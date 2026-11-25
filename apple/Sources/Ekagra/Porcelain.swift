import AppKit
import SwiftUI

// Porcelain's materials, measured from the reference shots (pixel samples, light mode) and carried over
// to graphite for dark mode with the same light direction:
// - Raised pills: a top-lit vertical gradient, a fine grey edge on the sides, a white line inside the
//   bottom edge and a wide soft shadow below. No hard outlines on top.
// - Orbs: a very pale body that deepens toward the bottom, a thin saturated rim, a thin icon in the tint.
//   The "lit" orb (a switch that is on) glows from the centre instead.
// - The primary button: a blue-grey face with a dark steel rim and a light inner line, set in a groove
//   with its own lighter steel rim.
// - Slider: a fine raised rail and a lilac-white capsule knob.

/// Every colour the materials use, for light or dark.
struct PorcelainPalette {
    var pillTop: Color, pillBottom: Color
    var edgeTop: Color, edgeSide: Color, edgeBottom: Color
    var innerBottom: Color
    var shadow: Color, shadowOpacity: Double
    var cardTop: Color, cardBottom: Color
    var railFill: Color, railTop: Color, railBottom: Color
    var faceTop: Color, faceBottom: Color, steel: Color, steelInner: Color
    var trackFill: Color, trackRim: Color, trackOuter: Color
    var orbBase: Color

    static let light = PorcelainPalette(
        pillTop: Color(hex: 0xF9FAFC), pillBottom: Color(hex: 0xE7ECF0),
        edgeTop: Color(hex: 0xE6EAED), edgeSide: Color(hex: 0xC3C8CB), edgeBottom: Color(hex: 0xD6DBDF),
        innerBottom: .white,
        shadow: Color(hex: 0x6C7E92), shadowOpacity: 0.12,
        cardTop: Color(hex: 0xFCFDFE), cardBottom: Color(hex: 0xF3F6F9),
        railFill: Color(hex: 0xF3F7F8), railTop: Color(hex: 0xD3D8DC), railBottom: Color(hex: 0xC2C9CF),
        faceTop: Color(hex: 0xEBF0F3), faceBottom: Color(hex: 0xB6C4CE), steel: Color(hex: 0x7F9BAE), steelInner: Color(hex: 0xD3DFE8),
        trackFill: Color(hex: 0xE2EAED), trackRim: Color(hex: 0xA3B9C6), trackOuter: Color(hex: 0xF2F8FB),
        orbBase: .white)

    static let dark = PorcelainPalette(
        pillTop: Color(hex: 0x3A414B), pillBottom: Color(hex: 0x272C33),
        edgeTop: Color(hex: 0x58616D), edgeSide: Color(hex: 0x171A1F), edgeBottom: Color(hex: 0x1E2228),
        innerBottom: .white.opacity(0.07),
        shadow: .black, shadowOpacity: 0.6,
        cardTop: Color(hex: 0x2E333B), cardBottom: Color(hex: 0x23272E),
        railFill: Color(hex: 0x2A3038), railTop: Color(hex: 0x14171B), railBottom: Color(hex: 0x434B56),
        faceTop: Color(hex: 0x616D7A), faceBottom: Color(hex: 0x323A44), steel: Color(hex: 0x7D90A0), steelInner: Color(hex: 0x76838F),
        trackFill: Color(hex: 0x1D2127), trackRim: Color(hex: 0x4D5B69), trackOuter: Color(hex: 0x3A424C),
        orbBase: Color(hex: 0x2C3239))
}

enum Porcelain {
    static func palette(_ t: Theme) -> PorcelainPalette { t.dark ? .dark : .light }
    static func shadow(_ t: Theme) -> Color { palette(t).shadow }

    /// `c` blended toward `toward` by `f` (0 = c, 1 = toward), in sRGB using value-type `Color.Resolved`
    /// (avoids AppKit `NSColor` bridging on every render). Works on macOS 14+.
    static func mix(_ c: Color, _ toward: Color, _ f: Double) -> Color {
        let env = EnvironmentValues()
        let a = c.resolve(in: env)
        let b = toward.resolve(in: env)
        let t = Float(min(1, max(0, f)))
        let inv = 1 - t
        return Color(.sRGB,
                     red: Double(a.red * inv + b.red * t),
                     green: Double(a.green * inv + b.green * t),
                     blue: Double(a.blue * inv + b.blue * t),
                     opacity: Double(a.opacity * inv + b.opacity * t))
    }
}

extension View {
    /// A raised pill or card. `size` is the shape's height, which scales the shadow like the reference.
    /// Reference edge, outside in: a fine grey line (lighter on top), a white band, then the body.
    func porcelainRaised<S: InsettableShape>(_ shape: S, _ t: Theme, lift: CGFloat = 1, size: CGFloat = 44) -> some View {
        let p = Porcelain.palette(t)
        return self
            .background(shape.fill(LinearGradient(colors: [p.pillTop, p.pillBottom], startPoint: .top, endPoint: .bottom)))
            // white band just inside the edge, brightest along the bottom (avoid sub-pixel offscreen blur)
            .overlay(shape.inset(by: 0.9).strokeBorder(
                LinearGradient(colors: [p.innerBottom.opacity(0.45), p.innerBottom.opacity(0.28), p.innerBottom.opacity(0.85)],
                               startPoint: .top, endPoint: .bottom), lineWidth: max(1.4, size * 0.035)))
            // fine edge: light on top, grey on the sides and bottom
            .overlay(shape.strokeBorder(
                LinearGradient(stops: [.init(color: p.edgeTop, location: 0), .init(color: p.edgeSide, location: 0.45),
                                       .init(color: p.edgeBottom, location: 1)],
                               startPoint: .top, endPoint: .bottom), lineWidth: max(0.7, size * 0.014)))
            .shadow(color: p.shadow.opacity(p.shadowOpacity * lift), radius: size * 0.26 * lift, y: size * 0.12 * lift)
    }

    /// The big surface everything sits on (panel, Settings, heads-up): a pane of frosted glass.
    func porcelainCard<S: InsettableShape>(_ shape: S, _ t: Theme, shadow: Bool = true) -> some View {
        let p = Porcelain.palette(t)
        return self
            .background(PorcelainGlass(shape: shape))
            .shadow(color: p.shadow.opacity(shadow ? (t.dark ? 0.5 : 0.11) : 0), radius: 34, y: 20)
            .shadow(color: p.shadow.opacity(shadow ? (t.dark ? 0.3 : 0.04) : 0), radius: 3, y: 2)
    }

    /// A groove pressed into the surface: shade inside the top edge, light along the bottom.
    func porcelainInset<S: InsettableShape>(_ shape: S, _ t: Theme) -> some View {
        let p = Porcelain.palette(t)
        return self
            .background(shape.fill(p.trackFill))
            .overlay(shape.stroke(p.shadow.opacity(t.dark ? 0.8 : 0.2), lineWidth: 3).blur(radius: 2).offset(y: 1.5).mask(shape))
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [p.edgeSide.opacity(t.dark ? 1 : 0.7), p.edgeSide.opacity(0.3), .white.opacity(t.dark ? 0.08 : 1)],
                               startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
    }

    /// The white socket a notification orb sits in (the row bulges round the orb).
    func porcelainSocket(_ t: Theme, size: CGFloat) -> some View {
        let p = Porcelain.palette(t)
        return self
            .padding(size * 0.17)
            .background(Circle().fill(LinearGradient(colors: [p.cardTop, p.cardBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white.opacity(t.dark ? 0.06 : 1), lineWidth: 1))
                .shadow(color: p.shadow.opacity(t.dark ? 0.45 : 0.07), radius: size * 0.16, y: size * 0.08))
    }
}

/// Whether Porcelain's glass blurs what is behind the window. Off in off-screen renders,
/// where there is no window to see through.
private struct PorcelainBackdropKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var porcelainBackdrop: Bool {
        get { self[PorcelainBackdropKey.self] }
        set { self[PorcelainBackdropKey.self] = newValue }
    }
}

/// The reference's background slab: milky frosted glass lit from the upper left. The desktop shows
/// through, blurred; the body fades from near-white at the top left to cool grey at the bottom right,
/// with a faint iridescent sheen, a soft light along the top-left edge and a little shade inside the
/// bottom-right edge. No outline. Reduce Transparency makes it opaque.
struct PorcelainGlass<S: InsettableShape>: View {
    var shape: S
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.porcelainBackdrop) private var backdrop

    var body: some View {
        let d = t.dark
        let see = backdrop && !reduce
        let shade = Porcelain.palette(t).shadow
        ZStack {
            if see { BehindWindowBlur(dark: d) }
            LinearGradient(stops: [.init(color: Color(hex: d ? 0x3B424C : 0xFFFFFF), location: 0),
                                   .init(color: Color(hex: d ? 0x2B3139 : 0xF5F7F9), location: 0.5),
                                   .init(color: Color(hex: d ? 0x1E2229 : 0xE8EDF1), location: 1)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(see ? (d ? 0.8 : 0.74) : (backdrop ? 1 : (d ? 0.86 : 0.8)))
            // faint iridescence, as in the reference's glass
            AngularGradient(colors: [Color(hex: 0xF6C9E4), Color(hex: 0xC9F2E2), Color(hex: 0xC6DDF8),
                                     Color(hex: 0xE3D2F8), Color(hex: 0xF6C9E4)],
                            center: UnitPoint(x: 0.2, y: 0.1))
                // plain opacity, no blend mode: a blend mode here made macOS draw the text of a
                // window laid straight on this glass (History) upside down
                .opacity(d ? 0.03 : 0.07)
            // soft light inside the top-left edge, a little shade inside the bottom-right
            shape.inset(by: 4).strokeBorder(
                LinearGradient(stops: [.init(color: .white.opacity(d ? 0.14 : 1), location: 0),
                                       .init(color: .white.opacity(0), location: 0.45),
                                       .init(color: shade.opacity(0), location: 0.6),
                                       .init(color: shade.opacity(d ? 0.35 : 0.1), location: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 10)
                .blur(radius: 7)
        }
        .clipShape(shape)
        // the glass edge: bright where the light hits, nearly gone where it doesn't
        .overlay(shape.strokeBorder(
            LinearGradient(colors: [.white.opacity(d ? 0.2 : 1), .white.opacity(d ? 0.04 : 0.25), .white.opacity(d ? 0.06 : 0.6)],
                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
    }
}

/// A pastel glass bead: a pale body lit from the upper left, a thin tinted rim that turns white along
/// the lower right, a white ring round the outside and a faint grey shadow. A thin icon in the tint.
/// `lit` is the reference's "on" switch: frosted mint glass with a blurred green core.
/// `bezel` sets it in a white socket, like the reference's notification rows.
struct Orb<Content: View>: View {
    var tint: Color
    var size: CGFloat
    var lit = false
    var bezel = false
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        let p = Porcelain.palette(t)
        let d = t.dark
        let centre = Porcelain.mix(tint, p.orbBase, d ? 0.86 : 0.94)
        let edge = Porcelain.mix(tint, p.orbBase, d ? 0.62 : (lit ? 0.8 : 0.72))
        let rim = Porcelain.mix(tint, .white, d ? 0.15 : 0.32)
        let bead = ZStack {
            Circle().fill(RadialGradient(colors: [centre, edge], center: UnitPoint(x: 0.4, y: 0.3),
                                         startRadius: 0, endRadius: size * 0.62))
            if lit {
                Circle().fill(RadialGradient(colors: [tint.opacity(d ? 0.85 : 0.9), Porcelain.mix(tint, .white, 0.4).opacity(0.5), .clear],
                                             center: .center, startRadius: 0, endRadius: size * 0.36))
                    .frame(width: size * 0.78, height: size * 0.78).blur(radius: size * 0.08)
            }
            // soft gloss in the upper left
            Ellipse().fill(RadialGradient(colors: [.white.opacity(d ? 0.14 : (lit ? 0.3 : 0.7)), .white.opacity(0)],
                                          center: .center, startRadius: 0, endRadius: size * 0.3))
                .frame(width: size * 0.62, height: size * 0.42).offset(x: -size * 0.08, y: -size * 0.2)
            // rim: tinted down the sides, fading out across the top and bottom
            Circle().strokeBorder(
                LinearGradient(stops: [.init(color: rim.opacity(0.88), location: 0), .init(color: rim.opacity(0.15), location: 0.42),
                                       .init(color: rim.opacity(0.15), location: 0.58), .init(color: rim.opacity(0.72), location: 1)],
                               startPoint: .leading, endPoint: .trailing),
                lineWidth: max(1, size * 0.03))
            // white catch-light along the bottom inside the rim
            Circle().inset(by: size * 0.02).strokeBorder(
                LinearGradient(colors: [.clear, .clear, .white.opacity(d ? 0.12 : 0.9)], startPoint: .top, endPoint: .bottom),
                lineWidth: max(1, size * 0.025))
            content.foregroundStyle(Porcelain.mix(tint, d ? .white : .black, d ? 0.12 : 0.04))
        }
        .frame(width: size, height: size)
        let ringed = bead
            .padding(max(0.8, size * 0.02))
            .background(Circle().fill(d ? Color(hex: 0x4A535E).opacity(0.6) : Color.white.opacity(0.85)))
            .shadow(color: p.shadow.opacity(d ? 0.5 : 0.13), radius: size * 0.1, y: size * 0.07)
        if bezel { ringed.porcelainSocket(t, size: size) } else { ringed }
    }
}

/// Full-width capsule sibling of `Orb` (with bezel socket): same pastel glass body, upper-left gloss,
/// tinted side rim, bottom catch-light and white socket bezel as the circular Forward button.
struct PorcelainPillOrb<Content: View>: View {
    var tint: Color
    var height: CGFloat
    var pressed: Bool
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        let p = Porcelain.palette(t)
        let d = t.dark
        let centre = Porcelain.mix(tint, p.orbBase, d ? 0.84 : 0.93)
        let edge = Porcelain.mix(tint, p.orbBase, d ? 0.60 : 0.72)
        let rim = Porcelain.mix(tint, .white, d ? 0.15 : 0.30)
        let socketPad: CGFloat = max(4, height * 0.11)
        let innerH = max(24, height - socketPad * 2)

        content
            .foregroundStyle(t.fg)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .frame(height: innerH)
            .background {
                ZStack {
                    Capsule().fill(LinearGradient(colors: pressed ? [edge, centre] : [centre, edge],
                                                  startPoint: .top, endPoint: .bottom))
                    // soft gloss along the upper edge
                    Capsule().inset(by: 2)
                        .fill(LinearGradient(colors: [.white.opacity(d ? 0.12 : 0.65), .clear],
                                             startPoint: .top, endPoint: .center))
                    // rim: tinted round the ends, softening across the straight edges
                    Capsule().strokeBorder(
                        LinearGradient(stops: [.init(color: rim.opacity(0.9), location: 0),
                                               .init(color: rim.opacity(0.22), location: 0.35),
                                               .init(color: rim.opacity(0.22), location: 0.65),
                                               .init(color: rim.opacity(0.85), location: 1)],
                                       startPoint: .leading, endPoint: .trailing),
                        lineWidth: 1.4)
                    // white catch-light along the bottom inside the rim
                    Capsule().inset(by: 1.4).strokeBorder(
                        LinearGradient(colors: [.clear, .clear, .white.opacity(d ? 0.12 : 0.88)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
                }
            }
            .padding(max(0.8, innerH * 0.025))
            .background(Capsule().fill(d ? Color(hex: 0x4A535E).opacity(0.55) : Color.white.opacity(0.85)))
            .shadow(color: p.shadow.opacity(d ? 0.45 : (pressed ? 0.06 : 0.13)), radius: pressed ? 2 : 4, y: pressed ? 1 : 2.5)
            .padding(socketPad)
            .background(Capsule().fill(LinearGradient(colors: [p.cardTop, p.cardBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(.white.opacity(d ? 0.06 : 1), lineWidth: 1))
                .shadow(color: p.shadow.opacity(d ? 0.45 : 0.07), radius: 6, y: 3))
            .scaleEffect(pressed ? 0.985 : 1)
    }
}

/// The reference's Send button: a blue-grey face with a dark steel rim and a light inner line,
/// sitting in a groove with a lighter steel rim.
struct PorcelainButtonFace: View {
    var height: CGFloat
    var pressed: Bool
    @Environment(\.theme) private var t

    var body: some View {
        let p = Porcelain.palette(t)
        let gap: CGFloat = max(3, height * 0.09)
        let mid = Porcelain.mix(p.steel, t.dark ? p.faceTop : .white, t.dark ? 0.8 : 0.82)
        ZStack {
            Capsule().fill(p.trackFill.opacity(0.7))
                .overlay(Capsule().strokeBorder(LinearGradient(stops: [.init(color: p.trackRim.opacity(0.55), location: 0),
                                                                        .init(color: p.trackRim.opacity(0.1), location: 0.25),
                                                                        .init(color: p.trackRim.opacity(0.1), location: 0.75),
                                                                        .init(color: p.trackRim.opacity(0.55), location: 1)],
                                                                 startPoint: .leading, endPoint: .trailing), lineWidth: 1))
            Capsule()
                .fill(LinearGradient(colors: pressed ? [p.faceBottom, p.faceTop] : [p.faceTop, p.faceBottom],
                                     startPoint: .top, endPoint: .bottom))
                // white catch-light just inside the top and bottom
                .overlay(Capsule().inset(by: 1.8).strokeBorder(
                    LinearGradient(colors: [.white.opacity(t.dark ? 0.15 : 0.78), .clear, .white.opacity(t.dark ? 0.08 : 0.5)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
                // steel rim: darkest round the ends, nearly white along the straight top and bottom
                .overlay(Capsule().strokeBorder(LinearGradient(stops: [.init(color: p.steel, location: 0),
                                                                        .init(color: mid, location: 0.2),
                                                                        .init(color: mid, location: 0.8),
                                                                        .init(color: p.steel, location: 1)],
                                                                 startPoint: .leading, endPoint: .trailing), lineWidth: 1.6))
                .shadow(color: p.shadow.opacity(t.dark ? 0.5 : 0.2), radius: pressed ? 1 : 4, y: pressed ? 0.5 : 2.5)
                .padding(gap)
        }
    }
}

/// The reference's slider knob: an upright white-to-lilac capsule, its rim lilac on the left and white on the right.
struct PorcelainKnob: View {
    var tint: Color
    @Environment(\.theme) private var t
    var body: some View {
        let p = Porcelain.palette(t)
        let d = t.dark
        Capsule()
            .fill(LinearGradient(colors: [Porcelain.mix(tint, p.orbBase, d ? 0.8 : 0.96),
                                          Porcelain.mix(tint, p.orbBase, d ? 0.55 : 0.84)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().inset(by: 1.6).strokeBorder(.white.opacity(d ? 0.1 : 0.7), lineWidth: 1))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [Porcelain.mix(tint, .white, d ? 0.05 : 0.2),
                                                                    Porcelain.mix(tint, .white, d ? 0.4 : 0.85)],
                                                           startPoint: .leading, endPoint: .trailing), lineWidth: 1.4))
            .shadow(color: p.shadow.opacity(d ? 0.55 : 0.2), radius: 3, y: 2.5)
    }
}

/// The reference's slider rail: raised, white along its top, with a fine grey outline.
struct PorcelainRail: View {
    var height: CGFloat = 6
    @Environment(\.theme) private var t
    var body: some View {
        let p = Porcelain.palette(t)
        Capsule().fill(LinearGradient(colors: [p.pillTop, p.railFill], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().inset(by: 0.8).strokeBorder(.white.opacity(t.dark ? 0.06 : 0.9), lineWidth: 0.8))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [p.railTop, p.railBottom],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .shadow(color: p.shadow.opacity(t.dark ? 0.4 : 0.12), radius: 1.5, y: 1)
            .frame(height: height)
    }
}
