import AppKit
import EkagraCore
import SwiftUI
import XCTest
@testable import Ekagra

/// Renders up-to-date README screenshots (Aurora Glass light & dark across every surface, plus the
/// 7-theme gallery strips) off screen with real Ekagra components over a blurred scenic backdrop.
/// Run with:
///   EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests
/// Without the environment variable the test skips cleanly.
@MainActor
final class ReadmeScreenshotsTests: XCTestCase {
    func testRenderReadmeScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["EKAGRA_README_SHOTS_DIR"] else {
            throw XCTSkip("Set EKAGRA_README_SHOTS_DIR to render README screenshots.")
        }
        let out = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            try save(FramedSurface(dark: dark, width: 392, height: 472) {
                PanelSample(id: .aurora, dark: dark)
            }, width: 540, to: out.appendingPathComponent("aurora-\(mode)-panel.jpg"))

            try save(FramedSurface(dark: dark, width: 342, height: 556) {
                MenuSample(id: .aurora, dark: dark)
            }, width: 488, to: out.appendingPathComponent("aurora-\(mode)-menu.jpg"))

            try save(FramedSurface(dark: dark, width: 432, height: 224) {
                HeadsUpSample(id: .aurora, dark: dark)
            }, width: 600, to: out.appendingPathComponent("aurora-\(mode)-headsup.jpg"))

            try save(BreakScreenSample(id: .aurora, dark: dark, size: CGSize(width: 600, height: 500)),
                     width: 600, to: out.appendingPathComponent("aurora-\(mode)-break.jpg"))

            try save(BreakScreenSample(id: .aurora, dark: dark, size: CGSize(width: 1280, height: 800)),
                     width: 1280, to: out.appendingPathComponent("aurora-\(mode)-break-screen.jpg"))

            try save(FramedSurface(dark: dark, width: 628, height: 768) {
                SettingsSample(id: .aurora, dark: dark)
            }, width: 640, to: out.appendingPathComponent("aurora-\(mode)-settings.jpg"))

            try save(FramedSurface(dark: dark, width: 628, height: 760) {
                HistorySample(id: .aurora, dark: dark, range: .week)
            }, width: 640, to: out.appendingPathComponent("aurora-\(mode)-history-week.jpg"))

            try save(FramedSurface(dark: dark, width: 628, height: 760) {
                HistorySample(id: .aurora, dark: dark, range: .month)
            }, width: 640, to: out.appendingPathComponent("aurora-\(mode)-history-month.jpg"))

            try save(ThemesStripSample(dark: dark),
                     width: 1800, to: out.appendingPathComponent("themes-\(mode).jpg"))
        }
    }

    private func save<V: View>(_ view: V, width targetWidth: Int, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let cg = try XCTUnwrap(renderer.cgImage)
        let aspect = Double(cg.height) / Double(cg.width)
        let targetHeight = max(1, Int((Double(targetWidth) * aspect).rounded()))

        guard let ctx = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            XCTFail("Could not create CGContext for \(url.lastPathComponent)")
            return
        }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        let scaled = try XCTUnwrap(ctx.makeImage())
        let rep = NSBitmapImageRep(cgImage: scaled)
        let data = try XCTUnwrap(rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88]))
        try data.write(to: url)
    }
}

// MARK: - Scenic macOS-style wallpaper backdrop (sharp behind window, blurred through glass cards)

private struct ScenicWallpaper: View {
    var dark: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let skyColors: [Color] = dark
                ? [Color(hex: 0x0B1528), Color(hex: 0x1D2944), Color(hex: 0x52394D), Color(hex: 0xA8574A), Color(hex: 0x1A2133)]
                : [Color(hex: 0x4E82B8), Color(hex: 0x89AED0), Color(hex: 0xDFB69C), Color(hex: 0xF3C59B), Color(hex: 0x5D7B9B)]
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: skyColors[0], location: 0.0),
                        .init(color: skyColors[1], location: 0.32),
                        .init(color: skyColors[2], location: 0.62),
                        .init(color: skyColors[3], location: 0.78),
                        .init(color: skyColors[4], location: 1.0),
                    ]),
                    startPoint: CGPoint(x: w * 0.2, y: 0),
                    endPoint: CGPoint(x: w * 0.8, y: h)
                )
            )

            // Warm sun / dusk bloom near horizon
            let sunCenter = CGPoint(x: w * 0.72, y: h * 0.68)
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        (dark ? Color(hex: 0xFF8858) : Color(hex: 0xFFE2B8)).opacity(dark ? 0.42 : 0.58),
                        (dark ? Color(hex: 0xC94F6D) : Color(hex: 0xF5A888)).opacity(dark ? 0.22 : 0.25),
                        .clear
                    ]),
                    center: sunCenter,
                    startRadius: 0,
                    endRadius: max(w, h) * 0.58
                )
            )

            // Cool teal / indigo secondary atmospheric glow
            let coolCenter = CGPoint(x: w * 0.22, y: h * 0.25)
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        (dark ? Color(hex: 0x3574A8) : Color(hex: 0x9AD2EC)).opacity(dark ? 0.34 : 0.38),
                        .clear
                    ]),
                    center: coolCenter,
                    startRadius: 0,
                    endRadius: max(w, h) * 0.52
                )
            )

            // Far ridge silhouette
            var farRidge = Path()
            farRidge.move(to: CGPoint(x: 0, y: h))
            farRidge.addLine(to: CGPoint(x: 0, y: h * 0.70))
            farRidge.addCurve(to: CGPoint(x: w * 0.45, y: h * 0.62),
                              control1: CGPoint(x: w * 0.16, y: h * 0.60),
                              control2: CGPoint(x: w * 0.30, y: h * 0.67))
            farRidge.addCurve(to: CGPoint(x: w, y: h * 0.72),
                              control1: CGPoint(x: w * 0.65, y: h * 0.56),
                              control2: CGPoint(x: w * 0.84, y: h * 0.64))
            farRidge.addLine(to: CGPoint(x: w, y: h))
            farRidge.closeSubpath()
            ctx.fill(farRidge, with: .linearGradient(
                Gradient(colors: [
                    dark ? Color(hex: 0x1F2B46).opacity(0.88) : Color(hex: 0x627D9E).opacity(0.62),
                    dark ? Color(hex: 0x0E1525) : Color(hex: 0x3D5573).opacity(0.82),
                ]),
                startPoint: CGPoint(x: 0, y: h * 0.58),
                endPoint: CGPoint(x: 0, y: h)
            ))

            // Near ridge / headland
            var nearRidge = Path()
            nearRidge.move(to: CGPoint(x: 0, y: h))
            nearRidge.addLine(to: CGPoint(x: 0, y: h * 0.82))
            nearRidge.addCurve(to: CGPoint(x: w * 0.52, y: h * 0.77),
                               control1: CGPoint(x: w * 0.20, y: h * 0.74),
                               control2: CGPoint(x: w * 0.38, y: h * 0.82))
            nearRidge.addCurve(to: CGPoint(x: w, y: h * 0.80),
                               control1: CGPoint(x: w * 0.72, y: h * 0.71),
                               control2: CGPoint(x: w * 0.86, y: h * 0.77))
            nearRidge.addLine(to: CGPoint(x: w, y: h))
            nearRidge.closeSubpath()
            ctx.fill(nearRidge, with: .linearGradient(
                Gradient(colors: [
                    dark ? Color(hex: 0x131A2C) : Color(hex: 0x384E68).opacity(0.85),
                    dark ? Color(hex: 0x090C16) : Color(hex: 0x223247),
                ]),
                startPoint: CGPoint(x: 0, y: h * 0.72),
                endPoint: CGPoint(x: 0, y: h)
            ))
        }
    }
}

/// Frames a surface over the wallpaper, supplying a genuinely blurred backdrop slice behind its card
/// so frosted glass themes (Aurora, Glass, Forest, Porcelain) render with realistic refraction.
private struct FramedSurface<Content: View>: View {
    var dark: Bool
    var width: CGFloat
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            ScenicWallpaper(dark: dark)
            content
        }
        .frame(width: width, height: height)
        .clipped()
    }
}

/// Behind-card frosted blur simulation that sits cleanly beneath `ThemeCard` when rendering off screen.
private struct GlassWallpaperUnderlay: View {
    var dark: Bool
    var radius: CGFloat
    var theme: Theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(radius, theme.radius), style: .continuous)
        if case .solid = theme.surface {
            EmptyView()
        } else {
            ScenicWallpaper(dark: dark)
                .blur(radius: 26)
                .clipShape(shape)
        }
    }
}

/// Authentic macOS concentric window traffic lights aligned inside the 52 pt unified titlebar.
private struct TrafficLightsOverlay: View {
    var minimizable: Bool
    var dark: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color(hex: 0xFF5F57))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.16), lineWidth: 0.5))
                .frame(width: 12, height: 12)
            Circle()
                .fill(minimizable ? Color(hex: 0xFEBC2E) : (dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)))
                .overlay(Circle().strokeBorder(Color.black.opacity(minimizable ? 0.16 : 0.08), lineWidth: 0.5))
                .frame(width: 12, height: 12)
            Circle()
                .fill(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.14))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5))
                .frame(width: 12, height: 12)
        }
        .padding(.leading, 20)
        .padding(.top, 20)
    }
}

// MARK: - Surface samples built from the real Ekagra components

private struct PanelSample: View {
    var id: ThemeID
    var dark: Bool
    var roundText: String = "2 of 4"
    var fraction: Double = 0.74
    var seconds: TimeInterval = 18 * 60 + 42

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        let accent = t.focus
        let usesHardware = t.dark && (t.id == .aurora || t.id == .midnight)
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Pill(text: "Focus · \(roundText)", dot: accent)
                HStack(spacing: 5) {
                    Image(systemName: "tag").font(.system(size: 10.5))
                    Text("Add focus label…").font(.system(size: 12.5))
                }
                .foregroundStyle(t.dim)
                .frame(height: 24)
            }
            TimerBlock(fraction: fraction, accent: accent, seconds: seconds, clockSize: 64)
            if usesHardware {
                HardwareMatrixButton(title: "Pause", isRunning: true, accent: accent) {}
                HStack(spacing: 3) {
                    Text("+5m")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(t.fg)
                        .padding(.horizontal, 11).frame(height: 30)
                        .background(Capsule().fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.32), lineWidth: 0.9)))
                    ForEach(["arrow.counterclockwise", "forward.fill", "chart.bar.fill", "gearshape"], id: \.self) { sym in
                        Image(systemName: sym).font(.system(size: 12.5, weight: .medium)).foregroundStyle(t.muted).frame(width: 30, height: 30)
                    }
                }
                .padding(3.5)
                .background(Capsule().fill(Color.white.opacity(0.07))
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)))
            } else {
                HStack(spacing: 8) {
                    Button {} label: { Image(systemName: "arrow.counterclockwise") }
                        .themedButton(.glass, fill: false, iconOnly: true)
                    Button {} label: { Text("Pause") }
                        .themedButton(.orbGlass(accent))
                    Button {} label: { Image(systemName: t.porcelain ? "forward" : "forward.fill") }
                        .themedButton(.glass, fill: false, iconOnly: true)
                }
                HStack(spacing: 6) {
                    Text("+5m")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(t.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(t.glass, in: Capsule())
                        .overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
                    Text("Space pauses")
                        .font(.system(size: 12))
                        .foregroundStyle(t.muted)
                    Spacer()
                    Image(systemName: "chart.bar.fill").frame(width: 28, height: 28).foregroundStyle(t.muted)
                    Image(systemName: "gearshape").frame(width: 28, height: 28).foregroundStyle(t.muted)
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 14)
        .frame(width: 340)
        .themeCard(glow: accent)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 38, theme: t))
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct MenuSample: View {
    var id: ThemeID
    var dark: Bool

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        let accent = t.focus
        let lines: [(title: String, trailing: String, muted: Bool, selected: Bool, sep: Bool)] = [
            ("Today · 3 focus · 1 h 15 min", "", true, false, false),
            ("Sync off · on this Mac", "", true, false, true),
            ("Pause", "⌃⌥Space", false, true, false),
            ("Skip to Break", "⌃⌥S", false, false, false),
            ("Restart Interval", "", false, false, false),
            ("Reset Cycle", "", false, false, false),
            ("Add 5 Minutes", "2 left", false, false, true),
            ("History…", "⌘Y", false, false, false),
            ("Settings…", "⌘,", false, false, true),
            ("Quit Ekagra", "⌘Q", false, false, false),
        ]

        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 6) {
                Pill(text: "Focus · 2 of 4", dot: accent)
                ClockText(seconds: 18 * 60 + 42, size: 34, accent: accent, suffix: " left")
                TimerGraphic(style: t.timer.strip, fraction: 0.74, accent: accent, small: true)
                    .frame(height: 22)
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            Rectangle().fill(t.rim2).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 5)

            ForEach(lines.indices, id: \.self) { i in
                let line = lines[i]
                HStack {
                    Text(line.title)
                    Spacer(minLength: 16)
                    Text(line.trailing)
                        .font(.system(size: 12))
                        .foregroundStyle(line.selected ? t.selectedFg.opacity(0.75) : t.muted)
                }
                .font(.system(size: line.muted ? 13 : 14))
                .foregroundStyle(line.selected ? t.selectedFg : (line.muted ? t.muted : t.fg))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background {
                    if line.selected {
                        let shape = RoundedRectangle(cornerRadius: min(12, t.tileRadius), style: .continuous)
                        if t.porcelain { Color.clear.porcelainRaised(shape, t, lift: 0.5) } else { shape.fill(t.row) }
                    }
                }
                if line.sep {
                    Rectangle().fill(t.rim2).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 5)
                }
            }
        }
        .padding(10)
        .frame(width: 290)
        .themeCard(glow: accent, radius: 26, glowY: 0.12)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 26, theme: t))
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct HeadsUpSample: View {
    var id: ThemeID
    var dark: Bool

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                (Text("0") + Text(":08").foregroundColor(t.dim))
                    .font(t.num(40)).tracking(-1.5).monospacedDigit().foregroundStyle(t.fg).themeNumerals(t.focus)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in 8 seconds").font(.system(size: 15, weight: .medium)).foregroundStyle(t.fg)
                    Text("Wrapping up focus").font(.system(size: 13)).foregroundStyle(t.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            DotCount(total: 10, lit: 8, color: t.focus).padding(.horizontal, 4)
            HStack(spacing: 8) {
                Button {} label: { Text("+5 min") }.themedButton(.primary(t.focus), height: 34)
                Button {} label: { Text("Skip Break") }.themedButton(.glass, height: 34)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(t.track)
                    Capsule().fill(t.fg.opacity(0.55)).frame(width: g.size.width * 0.68)
                }
            }
            .frame(height: 2)
        }
        .padding(14)
        .frame(width: 380)
        .themeCard(glow: t.focus, radius: 30, glowY: 0.62)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 30, theme: t))
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct BreakScreenSample: View {
    var id: ThemeID
    var dark: Bool
    var size: CGSize

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        let glow = t.brk
        ZStack {
            ScenicWallpaper(dark: dark)
                .blur(radius: 30)
                .scaleEffect(1.06)
            t.veil
            VStack(spacing: 18) {
                Pill(text: "Short Break · round 2 of 4", dot: glow)
                VStack(spacing: 6) {
                    Text("On a break").font(.system(size: 30, weight: .medium)).tracking(-0.5).foregroundStyle(t.fg)
                    Text("Look away from the screen and let your eyes rest.")
                        .font(.system(size: 14)).foregroundStyle(t.muted)
                }
                TimerBlock(fraction: 0.72, accent: glow, seconds: 3 * 60 + 36, clockSize: 92, scale: 1.15)
                HStack(spacing: 8) {
                    Button {} label: { Text("End Break Early") }.themedButton(.glass)
                    Button {} label: { Text("Hide") }.themedButton(.chargeKey(glow))
                }
                Text("Esc hides this screen. The break keeps running in the menu bar.")
                    .font(.system(size: 12)).foregroundStyle(t.muted)
            }
            .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 22)
            .frame(width: 500)
            .themeCard(glow: glow)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct SettingsSample: View {
    var id: ThemeID
    var dark: Bool

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        let shape = RoundedRectangle(cornerRadius: min(22, t.radius), style: .continuous)
        let standardThemes = ThemeID.allCases.filter { $0 != .highContrast }
        VStack(spacing: 0) {
            WindowTitleHeader(title: "Settings")
            Rectangle().fill(t.rim2.opacity(0.65)).frame(height: 1)

            ChipPicker(selection: .constant(SettingsTab.look),
                       options: SettingsTab.allCases.map { ($0, $0.title) })
                .padding(.top, 12)
                .padding(.bottom, 4)

            Color.clear
                .overlay(alignment: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        GroupHeading(text: "Look")
                        Well {
                            WellRow(divider: false) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Theme")
                                    VStack(spacing: 6) {
                                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                                            ForEach(standardThemes, id: \.self) { tid in
                                                ThemeSwatch(id: tid, selected: tid == id) {}
                                            }
                                        }
                                        ThemeSwatch(id: .highContrast, selected: id == .highContrast, trailingNote: "Accessibility") {}
                                    }
                                }
                            }
                            WellRow {
                                HStack {
                                    Text("Appearance")
                                    Spacer()
                                    ChipPicker(selection: .constant(dark ? AppearanceChoice.dark : .light),
                                               options: [(AppearanceChoice.system, "System"), (.light, "Light"), (.dark, "Dark")])
                                }
                            }
                            WellRow {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text("Timer font")
                                        Spacer()
                                        Text("Theme default").foregroundStyle(t.muted)
                                    }
                                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                        ClockFontSwatch(title: "Default", font: nil, selected: true) {}
                                        ForEach(ClockFont.allCases, id: \.self) { f in
                                            ClockFontSwatch(title: f.title, font: f, selected: false) {}
                                        }
                                    }
                                }
                            }
                        }

                        GroupHeading(text: "Dock & app icon")
                        Well {
                            WellRow(divider: false) {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                                    ForEach(AppIconStyle.allCases, id: \.self) { iconStyle in
                                        AppIconChoiceButton(style: iconStyle, selected: iconStyle == .glassDial) {}
                                    }
                                }
                            }
                        }
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(t.fg)
                    .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 18)
                }
                .clipped()
        }
        .frame(width: 580, height: 720)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.3, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 22, theme: t))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: false, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.25), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func styleChip(_ title: String, selected: Bool, t: Theme) -> some View {
        Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .foregroundStyle(selected ? t.selectedFg : t.fg)
            .background(selected ? t.row : t.glass, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? t.controlColor : t.rim2, lineWidth: 1))
    }

    private func stepRow(_ title: String, _ value: Int, _ range: ClosedRange<Int>, _ step: Int, _ unit: String, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            HStack {
                Text(title)
                Spacer(minLength: 12)
                DotStepper(value: .constant(value), range: range, step: step, unit: unit)
            }
        }
    }
}

private struct HistorySample: View {
    var id: ThemeID
    var dark: Bool
    var range: HistoryRange

    private static var demoDays: [DayStat] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let today = cal.startOfDay(for: Date())
        let pattern = [
            50, 75, 0, 100, 125, 25, 0,
            75, 100, 150, 50, 75, 0, 25,
            100, 125, 75, 0, 50, 100, 75,
            0, 50, 125, 100, 75, 150, 50, 100, 75
        ]
        return (0..<30).map { i in
            let d = cal.date(byAdding: .day, value: -(29 - i), to: today)!
            let mins = pattern[i]
            return DayStat(day: d, focusCount: mins / 25, minutes: mins)
        }
    }

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        let shape = RoundedRectangle(cornerRadius: min(22, t.radius), style: .continuous)
        let allDays = Self.demoDays
        let weekDays = Array(allDays.suffix(7))
        let weekStats = PeriodStats(days: weekDays, previousMinutes: 465)
        let monthStats = PeriodStats(days: allDays, previousMinutes: 1725)

        VStack(spacing: 0) {
            WindowTitleHeader(title: "History")
            Rectangle().fill(t.rim2.opacity(0.65)).frame(height: 1)

            VStack(spacing: 12) {
                ChipPicker(selection: .constant(range),
                           options: HistoryRange.allCases.map { ($0, $0.title) })

                if range == .week {
                    weekContent(days: weekDays, stats: weekStats, t: t)
                } else {
                    monthContent(days: allDays, stats: monthStats, t: t)
                }

                Text("Sync off · on this Mac · A paused interval counts the time that ran.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(t.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 20)
            Spacer(minLength: 0)
        }
        .frame(width: 580, height: 712)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.45, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 22, theme: t))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: true, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.25), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func hero(pill: String, trend: Int?, subtitle: String, minutes: Int, t: Theme) -> some View {
        VStack(spacing: 4) {
            Pill(text: pill, dot: trend == nil ? t.focus : nil, trend: trend)
            Text(subtitle).font(.system(size: 12.5)).foregroundStyle(t.muted)
            Num.duration(minutes: minutes, dim: t.dim)
                .font(t.num(46)).tracking(46 * t.numeralTracking).monospacedDigit()
                .foregroundStyle(t.fg).themeNumerals(t.focus)
        }
    }

    private func weekContent(days: [DayStat], stats s: PeriodStats, t: Theme) -> some View {
        let activeDays = days.filter { $0.minutes > 0 }.count
        let dailyAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        return VStack(spacing: 12) {
            hero(pill: s.trend.map { "\(abs($0))% vs last week" } ?? "Last 7 days",
                 trend: s.trend, subtitle: "Last 7 days", minutes: s.totalMinutes, t: t)
            Well {
                VStack(alignment: .leading, spacing: 8) {
                    Text(t.chart == .dots ? "Each dot is 10 minutes of focus" : "Minutes of focus per day")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(t.muted)
                    WeekChart(days: days).frame(height: 134)
                    HStack(spacing: 0) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            let isToday = i == days.count - 1
                            Text(isToday ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.system(size: 11, weight: isToday ? .semibold : .regular))
                                .foregroundStyle(isToday ? t.fg : t.muted)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(14)
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Focus intervals", value: Text("\(s.totalCount)"), note: "skipped ones don't count", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best day", value: Num.duration(minutes: s.best?.minutes ?? 0, dim: t.dim), note: s.bestWeekdayNote, compact: true)
                }
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Active-day average", value: Num.duration(minutes: dailyAvg, dim: t.dim), note: "\(activeDays) of 7 days active", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Current streak", value: Num.value("8", unit: " days", dim: t.dim), note: "best 8 days", compact: true)
                }
            }
        }
    }

    private func monthContent(days: [DayStat], stats s: PeriodStats, t: Theme) -> some View {
        let activeDays = days.filter { $0.minutes > 0 }.count
        let activeAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let intervalAvg = s.totalCount > 0 ? s.totalMinutes / s.totalCount : 0
        return VStack(spacing: 12) {
            hero(pill: s.trend.map { "\(abs($0))% vs prior 30 days" } ?? "Last 30 days",
                 trend: s.trend, subtitle: "Last 30 days", minutes: s.totalMinutes, t: t)
            Well {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Hover a day for details").font(.system(size: 12, weight: .medium)).foregroundStyle(t.muted)
                        Spacer()
                        Text("\(activeDays)/30 days").font(.system(size: 11)).foregroundStyle(t.dim).monospacedDigit()
                    }
                    MonthHeatmap(days: days, hoveredDay: .constant(nil))
                }
                .padding(14)
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Focus intervals", value: Text("\(s.totalCount)"), note: "avg \(intervalAvg) min each", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Best day", value: Num.duration(minutes: s.best?.minutes ?? 0, dim: t.dim), note: s.bestDateNote, compact: true)
                }
            }
            HStack(spacing: 6) {
                FrostTile(compact: true) {
                    TileText(key: "Active days", value: Num.value("\(activeDays)", unit: " of 30", dim: t.dim),
                             note: "avg \(HistoryMath.duration(minutes: activeAvg))/day", compact: true)
                }
                FrostTile(flip: true, compact: true) {
                    TileText(key: "Current streak", value: Num.value("8", unit: " days", dim: t.dim), note: "best 8 days", compact: true)
                }
            }
        }
    }
}

private struct ThemesStripSample: View {
    var dark: Bool

    var body: some View {
        HStack(spacing: 14) {
            ForEach(ThemeID.allCases, id: \.self) { id in
                FramedSurface(dark: dark, width: 372, height: 452) {
                    PanelSample(id: id, dark: dark)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(14)
        .background(dark ? Color(hex: 0x101319) : Color(hex: 0xEEF2F7))
    }
}
