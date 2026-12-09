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

            try save(FramedSurface(dark: dark, width: 548, height: 790) {
                SettingsSample(dark: dark)
            }, width: 580, to: out.appendingPathComponent("aura-\(mode)-settings.jpg"))

            try save(FramedSurface(dark: dark, width: 492, height: 632) {
                HistorySample(dark: dark, range: .week)
            }, width: 540, to: out.appendingPathComponent("aura-\(mode)-history-week.jpg"))

            try save(FramedSurface(dark: dark, width: 492, height: 632) {
                HistorySample(dark: dark, range: .month)
            }, width: 540, to: out.appendingPathComponent("aura-\(mode)-history-month.jpg"))
        }

        try save(MenuBarGlyphBoard(), width: 960, to: out.appendingPathComponent("aura-menubar-m2.jpg"))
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
        VStack(spacing: 14) {
            HStack {
                Pill(text: "Focus · 2 of 4", dot: accent)
                Spacer()
            }

            TimerBlock(fraction: 0.74, accent: accent, seconds: 18 * 60 + 42, clockSize: 78, scale: 1.34)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)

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
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)
        .frame(width: 356)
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
                HaloCircle(fraction: 0.74, accent: accent, compact: true, dark: t.dark, highContrast: t.highContrast).frame(width: 44, height: 44)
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
                    HaloCircle(fraction: 0.8, accent: t.focus, compact: true, dark: t.dark, highContrast: t.highContrast).frame(width: 58, height: 58)
                    ClockText(seconds: 8, size: 15.5, accent: t.focus, compactMinutes: true).frame(maxWidth: 40)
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
            RadialGradient(
                colors: [glow.opacity(dark ? 0.18 : 0.16), .clear],
                center: .center,
                startRadius: 20,
                endRadius: 460
            )
            VStack(spacing: 18) {
                Pill(text: "Short Break · 2 of 4", dot: glow, ghostSynced: true, revealed: false)
                TimerBlock(fraction: 0.72, accent: glow, seconds: 3 * 60 + 36, clockSize: 96, scale: 1.52)
                    .padding(.vertical, 4)
                HStack(spacing: 8) {
                    Button {} label: { Text("End Early") }.themedButton(.glass, height: 42)
                    Button {} label: { Text("Hide") }.themedButton(.primary(glow), height: 42)
                }
                .opacity(0.16)
                .saturation(0.35)
                Text("Esc to hide")
                    .font(.system(size: 11))
                    .tracking(0.25)
                    .foregroundStyle(t.fg)
                    .opacity(0.18)
                    .padding(.top, -6)
            }
            .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 20)
            .frame(width: 430)
            .crystalGlassCard(glow: glow, radius: 38)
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
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(spacing: 0) {
            WindowTitleHeader(title: "Settings")
            Rectangle().fill(t.divider).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                SettingsCadenceHeader(focusMinutes: 25, shortBreakMinutes: 5, roundsBeforeLongBreak: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)

                GroupHeading(text: "Appearance")
                Well {
                    WellRow(divider: false) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Color mode")
                                Text("Single Aura theme · Halo Circle").font(.system(size: 11.5)).foregroundStyle(t.muted)
                            }
                            Spacer()
                            ChipPicker(selection: .constant(dark ? AppearanceChoice.dark : .light),
                                       options: [(AppearanceChoice.system, "System"), (.light, "Light"), (.dark, "Dark")])
                        }
                    }
                }

                GroupHeading(text: "Intervals")
                Well {
                    stepRow("Focus", 25, 5...60, 5, "min", accent: t.focus, first: true)
                    stepRow("Short break", 5, 1...15, 1, "min", accent: t.brk)
                    stepRow("Long break", 15, 5...40, 5, "min", accent: t.brk)
                    stepRow("Long break after", 4, 2...8, 1, "focus", accent: t.focus)
                }

                GroupHeading(text: "Breaks", mint: true)
                Well {
                    WellRow(divider: false) {
                        HStack {
                            Text("Break alert")
                            Spacer()
                            ChipPicker(selection: .constant(BreakAlert.fullScreen),
                                       options: [(BreakAlert.fullScreen, "Full screen"), (.notification, "Notification")])
                        }
                    }
                    WellRow { Toggle("Heads-up 10 seconds before", isOn: .constant(true)).toggleStyle(ThemeSwitch(accent: t.brk)) }
                    WellRow { Toggle("Start breaks automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch(accent: t.brk)) }
                    WellRow { Toggle("Start focus automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch(accent: t.focus)) }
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
            .font(.system(size: 13))
            .foregroundStyle(t.fg)
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 18)
            Spacer(minLength: 0)
        }
        .frame(width: 488, height: 730)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.3, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 28))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: false, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.18), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func stepRow(_ title: String, _ value: Int, _ range: ClosedRange<Int>, _ step: Int, _ unit: String, accent: Color? = nil, first: Bool = false) -> some View {
        WellRow(divider: !first) {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                DotStepper(value: .constant(value), range: range, step: step, unit: unit, accent: accent)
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
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let allDays = Self.demoDays
        let weekDays = Array(allDays.suffix(7))
        let weekStats = PeriodStats(days: weekDays, previousMinutes: 465)
        let monthStats = PeriodStats(days: allDays, previousMinutes: 1725)

        VStack(spacing: 0) {
            WindowTitleHeader(title: "History")
            Rectangle().fill(t.divider).frame(height: 1)

            VStack(spacing: 14) {
                ChipPicker(selection: .constant(range),
                           options: HistoryRange.allCases.map { ($0, $0.title) })

                if range == .week {
                    weekContent(days: weekDays, stats: weekStats, t: t)
                } else {
                    monthContent(days: allDays, stats: monthStats, t: t)
                }

                Spacer(minLength: 4)

                Text("Off · on this Mac · Skipped intervals don’t count")
                    .font(.system(size: 10.5))
                    .foregroundStyle(t.fg)
                    .opacity(0.30)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 16)
        }
        .frame(width: 430, height: 572)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.42, shadow: false)
        .background(GlassWallpaperUnderlay(dark: dark, radius: 28))
        .overlay(alignment: .topLeading) { TrafficLightsOverlay(minimizable: true, dark: dark) }
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.55 : 0.18), radius: 22, y: 12)
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func weekContent(days: [DayStat], stats s: PeriodStats, t: Theme) -> some View {
        let activeDays = days.filter { $0.minutes > 0 }.count
        let dailyAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let stepMins = WeekChart.stepMinutes(for: days)
        let bestParts = HistoryView.splitDuration(s.best?.minutes ?? 0)
        return VStack(spacing: 14) {
            HistoryHeroHeader(
                pillText: s.trend.map { "\(abs($0))% vs last week" } ?? "Last 7 days",
                trend: s.trend,
                minutes: s.totalMinutes
            )
            HistoryVizBox(
                caption: "Each dot = \(stepMins) min focus",
                captionActive: false,
                rightText: "avg \(HistoryView.compactDuration(dailyAvg))/d",
                rightMint: false
            ) {
                VStack(spacing: 6) {
                    WeekChart(days: days).frame(height: 142)
                    HStack(spacing: 0) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            let isToday = i == days.count - 1
                            Text(isToday ? "Today" : d.day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.system(size: 10.5, weight: isToday ? .semibold : .regular))
                                .foregroundStyle(isToday ? (t.dark ? t.brkHi : Color(hex: 0x1F8456)) : t.muted)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            HistoryStatStrip(items: [
                HistoryStatItem(key: "Intervals", value: "\(s.totalCount)", unit: "", note: "\(activeDays) of 7 active", mint: false),
                HistoryStatItem(key: "Best day", value: bestParts.0, unit: bestParts.1, note: s.bestWeekdayNote, mint: false),
                HistoryStatItem(key: "Streak", value: "8", unit: "d", note: "best 8 days", mint: true),
            ])
        }
    }

    private func monthContent(days: [DayStat], stats s: PeriodStats, t: Theme) -> some View {
        let activeDays = days.filter { $0.minutes > 0 }.count
        let activeAvg = activeDays > 0 ? s.totalMinutes / activeDays : 0
        let intervalAvg = s.totalCount > 0 ? s.totalMinutes / s.totalCount : 0
        return VStack(spacing: 14) {
            HistoryHeroHeader(
                pillText: s.trend.map { "\(abs($0))% vs prior 30d" } ?? "Last 30 days",
                trend: s.trend,
                minutes: s.totalMinutes
            )
            HistoryVizBox(
                caption: "30-day dot constellation · size = depth",
                captionActive: false,
                rightText: "\(activeDays)/30 active",
                rightMint: false
            ) {
                MonthHeatmap(days: days, hoveredDay: .constant(nil))
            }
            HistoryStatStrip(items: [
                HistoryStatItem(key: "Active", value: "\(activeDays)", unit: "/30", note: "avg \(HistoryView.compactDuration(activeAvg))/d", mint: false),
                HistoryStatItem(key: "Intervals", value: "\(s.totalCount)", unit: "", note: "avg \(intervalAvg)m each", mint: false),
                HistoryStatItem(key: "Streak", value: "8", unit: "d", note: "best 8 days", mint: true),
            ])
        }
    }
}

/// Renders the real M2 7-dot hexagonal menu-bar icon states across both Dark and Light macOS bars.
private struct MenuBarGlyphBoard: View {
    private static let states: [(label: String, state: Glyph.State)] = [
        ("Idle / Done", .idle),
        ("Focus 100%", .focus(fraction: 1.0)),
        ("Focus 55%", .focus(fraction: 0.55)),
        ("Focus 12%", .focus(fraction: 0.12)),
        ("Paused", .paused),
        ("Overtime", .overtime),
        ("Break 65%", .rest(fraction: 0.65)),
    ]

    var body: some View {
        VStack(spacing: 0) {
            strip(dark: true)
            strip(dark: false)
        }
        .frame(width: 720, height: 224)
    }

    private func strip(dark: Bool) -> some View {
        ZStack {
            StudioWallpaper(dark: dark)
            VStack(spacing: 10) {
                HStack {
                    Text(dark ? "DARK MENU BAR · D5 DOCK × 1A OLED HYBRID" : "LIGHT MENU BAR · D5 DOCK × 1A OLED HYBRID")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(dark ? Color.white.opacity(0.55) : Color(hex: 0x151821, 0.55))
                    Spacer()
                }
                HStack(spacing: 10) {
                    ForEach(Self.states.indices, id: \.self) { i in
                        let item = Self.states[i]
                        VStack(spacing: 6) {
                            Image(nsImage: renderGlyph(item.state, dark: dark))
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 32, height: 32)
                            Text(item.label)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(dark ? Color.white.opacity(0.76) : Color(hex: 0x151821, 0.74))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(dark ? Color.white.opacity(0.12) : Color.white.opacity(0.88), lineWidth: 1)
                        )
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(height: 112)
        .clipped()
    }

    private func renderGlyph(_ state: Glyph.State, dark: Bool) -> NSImage {
        let src = Glyph.image(state)
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let out = NSImage(size: NSSize(width: 36, height: 36))
        out.lockFocus()
        appearance?.performAsCurrentDrawingAppearance {
            if src.isTemplate {
                let tinted = NSImage(size: NSSize(width: 36, height: 36))
                tinted.lockFocus()
                src.draw(in: NSRect(x: 0, y: 0, width: 36, height: 36))
                (dark ? NSColor.white.withAlphaComponent(0.92) : NSColor.black.withAlphaComponent(0.86)).setFill()
                NSRect(x: 0, y: 0, width: 36, height: 36).fill(using: .sourceAtop)
                tinted.unlockFocus()
                tinted.draw(in: NSRect(x: 0, y: 0, width: 36, height: 36))
            } else {
                src.draw(in: NSRect(x: 0, y: 0, width: 36, height: 36))
            }
        }
        out.unlockFocus()
        return out
    }
}
