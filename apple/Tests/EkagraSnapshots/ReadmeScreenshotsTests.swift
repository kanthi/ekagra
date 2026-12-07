import AppKit
import EkagraCore
import SwiftUI
import XCTest
@testable import Ekagra

/// Renders up-to-date Aura Prism Bento screenshots (Light & Dark across all 6 surfaces) off screen
/// with real Ekagra components over a sunlit / dark studio backdrop.
/// Run with:
///   EKAGRA_README_SHOTS_DIR=../docs/screenshots swift test --filter ReadmeScreenshotsTests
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
            try save(FramedSurface(dark: dark, width: 416, height: 544) {
                PanelSample(dark: dark)
            }, width: 540, to: out.appendingPathComponent("aura-\(mode)-panel.jpg"))

            try save(FramedSurface(dark: dark, width: 346, height: 540) {
                MenuSample(dark: dark)
            }, width: 488, to: out.appendingPathComponent("aura-\(mode)-menu.jpg"))

            try save(FramedSurface(dark: dark, width: 432, height: 220) {
                HeadsUpSample(dark: dark)
            }, width: 600, to: out.appendingPathComponent("aura-\(mode)-headsup.jpg"))

            try save(BreakScreenSample(dark: dark, size: CGSize(width: 560, height: 640)),
                     width: 600, to: out.appendingPathComponent("aura-\(mode)-break.jpg"))

            try save(BreakScreenSample(dark: dark, size: CGSize(width: 1280, height: 800)),
                     width: 1280, to: out.appendingPathComponent("aura-\(mode)-break-screen.jpg"))

            try save(FramedSurface(dark: dark, width: 640, height: 800) {
                SettingsSample(dark: dark)
            }, width: 640, to: out.appendingPathComponent("aura-\(mode)-settings.jpg"))

            try save(FramedSurface(dark: dark, width: 640, height: 760) {
                HistorySample(dark: dark, range: .week)
            }, width: 640, to: out.appendingPathComponent("aura-\(mode)-history-week.jpg"))

            try save(FramedSurface(dark: dark, width: 640, height: 760) {
                HistorySample(dark: dark, range: .month)
            }, width: 640, to: out.appendingPathComponent("aura-\(mode)-history-month.jpg"))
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

// MARK: - Studio Wallpaper Backdrop (Sunlit limestone light / smoked obsidian dark)

private struct StudioWallpaper: View {
    var dark: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let baseColors: [Color] = dark
                ? [Color(hex: 0x090B0F), Color(hex: 0x10141B), Color(hex: 0x0B0F14)]
                : [Color(hex: 0xEFEAE4), Color(hex: 0xDDD6CD), Color(hex: 0xEDE9E4)]
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: baseColors),
                    startPoint: .zero,
                    endPoint: CGPoint(x: w, y: h)
                )
            )
            // Soft pastel tomato accent glow
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        Color(hex: 0xE87461).opacity(dark ? 0.20 : 0.16),
                        .clear,
                    ]),
                    center: CGPoint(x: w * 0.22, y: h * 0.20),
                    startRadius: 0,
                    endRadius: max(w, h) * 0.52
                )
            )
            // Soft pastel green accent glow
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [
                        Color(hex: 0x4EB987).opacity(dark ? 0.18 : 0.20),
                        .clear,
                    ]),
                    center: CGPoint(x: w * 0.84, y: h * 0.82),
                    startRadius: 0,
                    endRadius: max(w, h) * 0.56
                )
            )
        }
    }
}

private struct FramedSurface<Content: View>: View {
    var dark: Bool
    var width: CGFloat
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            StudioWallpaper(dark: dark)
            content
        }
        .frame(width: width, height: height)
        .clipped()
    }
}

private struct GlassWallpaperUnderlay: View {
    var dark: Bool
    var radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        StudioWallpaper(dark: dark)
            .blur(radius: 26)
            .clipShape(shape)
    }
}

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

// MARK: - Surface samples built from real Aura Prism Bento components

private struct PanelSample: View {
    var dark: Bool

    var body: some View {
        let t = Theme.make(dark: dark)
        let accent = t.focus
        VStack(spacing: 12) {
            HStack {
                Pill(text: "Focus · 2 of 4", dot: accent)
                Spacer()
                Text("Space").font(.system(size: 11, weight: .medium)).foregroundStyle(t.muted)
            }

            TimerBlock(fraction: 0.74, accent: accent, seconds: 18 * 60 + 42, clockSize: 56)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background { PrismBentoSurface(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isBreak: false) }

            HStack(spacing: 8) {
                Button {} label: { Image(systemName: "arrow.counterclockwise") }
                    .themedButton(.glass, height: 42, fill: false, iconOnly: true)
                Button {} label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(accent.opacity(0.24)).overlay(Circle().strokeBorder(accent, lineWidth: 1))
                            Image(systemName: "pause.fill").font(.system(size: 9, weight: .bold))
                        }.frame(width: 21, height: 21)
                        Text("Pause")
                        Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .semibold)).opacity(0.55)
                    }
                }.themedButton(.orbGlass(accent), height: 42)
                Button {} label: { Image(systemName: "forward.fill") }
                    .themedButton(.glass, height: 42, fill: false, iconOnly: true)
            }

            HStack {
                Text("+5m").font(.system(size: 11, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 4)
                    .background(t.bentoBg, in: Capsule()).overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
                Text("Space pauses").font(.system(size: 11.5)).foregroundStyle(t.muted)
                Spacer()
                Button {} label: { Image(systemName: "chart.bar.fill").font(.system(size: 11.5)) }
                    .themedButton(.glass, height: 28, fill: false, iconOnly: true)
                Button {} label: { Image(systemName: "gearshape").font(.system(size: 11.5)) }
                    .themedButton(.glass, height: 28, fill: false, iconOnly: true)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
        .frame(width: 344)
        .themeCard(glow: accent, radius: 32)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 32))
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct MenuSample: View {
    var dark: Bool

    var body: some View {
        let t = Theme.make(dark: dark)
        let accent = t.focus
        let lines: [(title: String, trailing: String, muted: Bool, selected: Bool, sep: Bool)] = [
            ("Today · 4 focus · 1 h 40 min", "", true, false, false),
            ("Sync off · on this Mac", "", true, false, true),
            ("Pause", "⌃⌥Space", false, true, false),
            ("Skip to Break", "⌃⌥S", false, false, false),
            ("Restart Interval", "", false, false, false),
            ("Add 5 Minutes", "2 left", false, false, true),
            ("History…", "⌘Y", false, false, false),
            ("Settings…", "⌘,", false, false, true),
            ("Quit Ekagra", "⌘Q", false, false, false),
        ]

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(accent).frame(width: 6.5, height: 6.5)
                        Text("Focus · 2 of 4").font(.system(size: 11.5, weight: .medium)).foregroundStyle(t.muted)
                    }
                    ClockText(seconds: 18 * 60 + 42, size: 26, accent: accent, suffix: " left")
                }
                Spacer(minLength: 4)
                HaloCircle(fraction: 0.74, accent: accent, compact: true).frame(width: 44, height: 44)
            }
            .padding(12)
            .background { PrismBentoSurface(shape: RoundedRectangle(cornerRadius: 18, style: .continuous), isBreak: false) }
            .padding(.bottom, 4)

            ForEach(lines.indices, id: \.self) { i in
                let line = lines[i]
                let rowShape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                HStack {
                    Text(line.title)
                    Spacer(minLength: 14)
                    Text(line.trailing)
                        .font(.system(size: 11.5))
                        .foregroundStyle(line.selected ? t.ctaInk(for: accent).opacity(0.78) : t.muted)
                }
                .font(.system(size: line.muted ? 12 : 13, weight: line.selected ? .medium : .regular))
                .foregroundStyle(line.selected ? t.ctaInk(for: accent) : (line.muted ? t.muted : t.fg))
                .padding(.horizontal, 10).padding(.vertical, 6.5)
                .background {
                    if line.selected {
                        ZStack {
                            rowShape.fill(accent.opacity(t.dark ? 0.24 : 0.18))
                            rowShape.fill(Color.white.opacity(t.dark ? 0.06 : 0.22))
                        }
                        .overlay(rowShape.strokeBorder(accent.opacity(t.dark ? 0.56 : 0.52), lineWidth: 1))
                    }
                }
                if line.sep {
                    Rectangle().fill(t.divider).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
                }
            }
        }
        .padding(10)
        .frame(width: 288)
        .themeCard(glow: accent, radius: 26, glowY: 0.14)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 26))
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct HeadsUpSample: View {
    var dark: Bool

    var body: some View {
        let t = Theme.make(dark: dark)
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    HaloCircle(fraction: 0.8, accent: t.focus, compact: true).frame(width: 58, height: 58)
                    (Text("0") + Text(":08").foregroundColor(t.dim))
                        .font(t.num(12.5)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: 36).foregroundStyle(t.fg)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in 8 seconds").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(t.fg)
                    Text("Wrapping up focus").font(.system(size: 12.5)).foregroundStyle(t.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {} label: { Image(systemName: "xmark").font(.system(size: 10.5, weight: .semibold)) }
                    .themedButton(.glass, height: 26, fill: false, iconOnly: true)
            }
            HStack(spacing: 8) {
                Button {} label: { Text("+5 min") }.themedButton(.primary(t.focus), height: 34)
                Button {} label: { Text("Skip Break") }.themedButton(.glass, height: 34)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(t.track)
                    Capsule().fill(LinearGradient(colors: [t.focus, t.focusHi], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * 0.65)
                }
            }
            .frame(height: 2.5)
        }
        .padding(14)
        .frame(width: 372)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.55)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 28))
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct BreakScreenSample: View {
    var dark: Bool
    var size: CGSize

    var body: some View {
        let t = Theme.make(dark: dark)
        let glow = t.brk
        ZStack {
            StudioWallpaper(dark: dark)
                .blur(radius: 26)
                .scaleEffect(1.06)
            t.veil
            VStack(spacing: 16) {
                Pill(text: "Short Break · round 2 of 4", dot: glow)
                VStack(spacing: 5) {
                    Text("On a break").font(.system(size: 28, weight: .semibold)).tracking(-0.5).foregroundStyle(t.fg)
                    Text("Look away from the screen and let your eyes rest.")
                        .font(.system(size: 13.5)).foregroundStyle(t.muted)
                }
                TimerBlock(fraction: 0.72, accent: glow, seconds: 3 * 60 + 36, clockSize: 72, scale: 1.05)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background { PrismBentoSurface(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isBreak: true) }
                HStack(spacing: 8) {
                    Button {} label: { Text("End Break Early") }.themedButton(.glass, height: 42)
                    Button {} label: { Text("Hide") }.themedButton(.primary(glow), height: 42)
                }
                Text("Esc hides this screen. The break keeps running in the menu bar.")
                    .font(.system(size: 11.5)).foregroundStyle(t.muted)
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 18)
            .frame(width: 484)
            .themeCard(glow: glow, radius: 34)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }
}

private struct SettingsSample: View {
    var dark: Bool

    var body: some View {
        let t = Theme.make(dark: dark)
        let shape = RoundedRectangle(cornerRadius: min(22, t.radius), style: .continuous)
        VStack(spacing: 0) {
            WindowTitleHeader(title: "Settings")
            Rectangle().fill(t.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                GroupHeading(text: "Appearance")
                Well {
                    WellRow(divider: false) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Color mode")
                                Text("Single Aura theme · Halo Circle").font(.system(size: 12)).foregroundStyle(t.muted)
                            }
                            Spacer()
                            ChipPicker(selection: .constant(dark ? AppearanceChoice.dark : .light),
                                       options: [(AppearanceChoice.system, "System"), (.light, "Light"), (.dark, "Dark")])
                        }
                    }
                }

                GroupHeading(text: "Intervals")
                Well {
                    stepRow("Focus", 25, 5...60, 5, "min", first: true)
                    stepRow("Short break", 5, 1...15, 1, "min")
                    stepRow("Long break", 15, 5...40, 5, "min")
                    stepRow("Long break after", 4, 2...8, 1, "focus")
                }

                GroupHeading(text: "Breaks")
                Well {
                    WellRow(divider: false) {
                        HStack {
                            Text("Break alert")
                            Spacer()
                            ChipPicker(selection: .constant(BreakAlert.fullScreen),
                                       options: [(BreakAlert.fullScreen, "Full screen"), (.notification, "Notification")])
                        }
                    }
                    WellRow { Toggle("Heads-up 10 seconds before", isOn: .constant(true)).toggleStyle(ThemeSwitch()) }
                    WellRow { Toggle("Start breaks automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch()) }
                    WellRow { Toggle("Start focus automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch()) }
                }

                GroupHeading(text: "Menu bar")
                Well {
                    WellRow(divider: false) {
                        HStack {
                            Text("Show")
                            Spacer()
                            ChipPicker(selection: .constant(MenuBarDisplay.glyphAndTime),
                                       options: [(MenuBarDisplay.glyphAndTime, "Icon and time"), (.glyphOnly, "Icon"), (.timeOnly, "Time")])
                        }
                    }
                }
            }
            .font(.system(size: 14))
            .foregroundStyle(t.fg)
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 18)
            Spacer(minLength: 0)
        }
        .frame(width: 580, height: 740)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.3, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 22))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: false, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.22), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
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
        let t = Theme.make(dark: dark)
        let shape = RoundedRectangle(cornerRadius: min(22, t.radius), style: .continuous)
        let allDays = Self.demoDays
        let weekDays = Array(allDays.suffix(7))
        let weekStats = PeriodStats(days: weekDays, previousMinutes: 465)
        let monthStats = PeriodStats(days: allDays, previousMinutes: 1725)

        VStack(spacing: 0) {
            WindowTitleHeader(title: "History")
            Rectangle().fill(t.divider).frame(height: 1)

            VStack(spacing: 12) {
                ChipPicker(selection: .constant(range),
                           options: HistoryRange.allCases.map { ($0, $0.title) })

                if range == .week {
                    weekContent(days: weekDays, stats: weekStats, t: t)
                } else {
                    monthContent(days: allDays, stats: monthStats, t: t)
                }

                Text("Off · on this Mac · A paused interval counts the time that ran.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(t.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 20)
            Spacer(minLength: 0)
        }
        .frame(width: 580, height: 700)
        .themeCard(glow: t.focus, radius: 22, glowY: 0.45, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 22))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: true, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.22), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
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
                    Text("Minutes of focus per day").font(.system(size: 12, weight: .medium)).foregroundStyle(t.muted)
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
