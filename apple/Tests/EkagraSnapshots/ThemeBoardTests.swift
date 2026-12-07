import AppKit
import SwiftUI
import XCTest
import EkagraCore
@testable import Ekagra

/// Renders a board of the Aura Prism Bento components (panel, Settings rows, buttons, heads-up)
/// in light and dark to PNG, off screen. Run with:
///   EKAGRA_SNAPSHOT_DIR=/some/folder swift test --filter EkagraSnapshots
@MainActor
final class ThemeBoardTests: XCTestCase {
    func testRenderBoards() throws {
        guard let dir = ProcessInfo.processInfo.environment["EKAGRA_SNAPSHOT_DIR"] else {
            throw XCTSkip("Set EKAGRA_SNAPSHOT_DIR to render theme boards.")
        }
        let dirURL = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        for dark in [false, true] {
            let r = ImageRenderer(content: AuraBoard(dark: dark))
            r.scale = 2
            let img = try XCTUnwrap(r.nsImage)
            let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(img.tiffRepresentation)))
            let url = dirURL.appendingPathComponent("aura-\(dark ? "dark" : "light").png")
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
        }
    }
}

private struct AuraBoard: View {
    var dark: Bool

    var body: some View {
        let t = Theme.make(dark: dark)
        HStack(alignment: .top, spacing: 40) {
            panel(t)
            VStack(spacing: 34) {
                settings(t)
                headsUp(t)
            }
        }
        .padding(56)
        .background(dark ? Color(hex: 0x0A0D12) : Color(hex: 0xEAE5DF))
        .environment(\.theme, t)
        .environment(\.liveWindowBlur, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func panel(_ t: Theme) -> some View {
        VStack(spacing: 12) {
            HStack {
                Pill(text: "Focus · 2 of 4", dot: t.focus)
                Spacer()
                Text("Space").font(.system(size: 11, weight: .medium)).foregroundStyle(t.muted)
            }
            TimerBlock(fraction: 0.74, accent: t.focus, seconds: 18 * 60 + 42, clockSize: 56)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background { PrismBentoSurface(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isBreak: false) }
            HStack(spacing: 8) {
                Button {} label: { Image(systemName: "arrow.counterclockwise") }.themedButton(.glass, height: 42, fill: false, iconOnly: true)
                Button {} label: { Text("Pause") }.themedButton(.orbGlass(t.focus), height: 42)
                Button {} label: { Image(systemName: "forward.fill") }.themedButton(.glass, height: 42, fill: false, iconOnly: true)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
        .frame(width: 344)
        .themeCard(glow: t.focus)
    }

    private func settings(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupHeading(text: "Appearance")
            Well {
                WellRow(divider: false) {
                    row("Color mode") {
                        ChipPicker(selection: .constant(dark ? 2 : 1), options: [(0, "System"), (1, "Light"), (2, "Dark")])
                    }
                }
            }
            GroupHeading(text: "Intervals")
            Well {
                WellRow(divider: false) { row("Focus") { DotStepper(value: .constant(25), range: 5...60, step: 5, unit: "min") } }
                WellRow { row("Short break") { DotStepper(value: .constant(5), range: 1...15, step: 1, unit: "min") } }
            }
            GroupHeading(text: "Breaks")
            Well {
                WellRow(divider: false) { Toggle("Heads-up 10 seconds before", isOn: .constant(true)).toggleStyle(ThemeSwitch()) }
                WellRow { Toggle("Start breaks automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch()) }
            }
            HStack(spacing: 10) {
                Button("Export…") {}.themedButton(.glass, height: 34)
                Button("Start Break") {}.themedButton(.primary(t.brk), height: 34)
            }
            .padding(.top, 6)
        }
        .foregroundStyle(t.fg)
        .font(.system(size: 13))
        .padding(22)
        .frame(width: 460)
        .themeCard(glow: t.brk)
    }

    private func headsUp(_ t: Theme) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    HaloCircle(fraction: 0.8, accent: t.focus, compact: true).frame(width: 58, height: 58)
                    (Text("0") + Text(":08").foregroundColor(t.dim))
                        .font(t.num(12.5)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: 36).foregroundStyle(t.fg)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in 8 seconds").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(t.fg)
                    Text("Wrapping up focus").font(.system(size: 12.5)).foregroundStyle(t.muted)
                }
                Spacer(minLength: 4)
                Button {} label: { Image(systemName: "xmark").font(.system(size: 10.5, weight: .semibold)) }
                    .themedButton(.glass, height: 26, fill: false, iconOnly: true)
            }
            HStack(spacing: 8) {
                Button("+5 min") {}.themedButton(.primary(t.focus), height: 34)
                Button("Skip Break") {}.themedButton(.glass, height: 34)
            }
        }
        .padding(16)
        .frame(width: 372)
        .themeCard(glow: t.focus)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack { Text(label); Spacer(minLength: 12); control() }
    }
}
