import AppKit
import SwiftUI
import XCTest
import EkagraCore
@testable import Ekagra

/// Renders a board of one theme's components (panel, Settings rows, buttons, heads-up) in light and dark
/// to PNG, off screen. Run with:
///   EKAGRA_SNAPSHOT_DIR=/some/folder EKAGRA_SNAPSHOT_THEMES=porcelain swift test --filter EkagraSnapshots
/// Nothing is shown and nothing is saved besides the PNGs; the app itself never starts.
@MainActor
final class ThemeBoardTests: XCTestCase {
    func testRenderBoards() throws {
        guard let dir = ProcessInfo.processInfo.environment["EKAGRA_SNAPSHOT_DIR"] else {
            throw XCTSkip("Set EKAGRA_SNAPSHOT_DIR to render theme boards.")
        }
        let names = (ProcessInfo.processInfo.environment["EKAGRA_SNAPSHOT_THEMES"] ?? "porcelain").split(separator: " ")
        for name in names {
            guard let id = ThemeID(rawValue: String(name)) else { XCTFail("Unknown theme \(name)"); continue }
            for dark in [false, true] {
                let r = ImageRenderer(content: ThemeBoard(id: id, dark: dark))
                r.scale = 2
                let img = try XCTUnwrap(r.nsImage)
                let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(img.tiffRepresentation)))
                let url = URL(fileURLWithPath: dir).appendingPathComponent("\(id.rawValue)-\(dark ? "dark" : "light").png")
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
            }
        }
    }
}

/// Static stand-ins for the panel, a Settings group and the heads-up card, built from the real components.
private struct ThemeBoard: View {
    var id: ThemeID
    var dark: Bool

    var body: some View {
        let t = Theme.make(id, dark: dark, timer: nil)
        HStack(alignment: .top, spacing: 40) {
            panel(t)
            VStack(spacing: 34) {
                settings(t)
                headsUp(t)
            }
        }
        .padding(56)
        .background { if t.porcelain { PorcelainBackdrop(dark: dark) } else { dark ? Color.black : Color(hex: 0xDDE3EA) } }
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
        .tint(t.controlColor)
    }

    private func panel(_ t: Theme) -> some View {
        VStack(spacing: 14) {
            Pill(text: "Focus · 2 of 4", dot: t.focus)
            Text("Essay draft").font(.system(size: 15)).foregroundStyle(t.fg.opacity(0.85))
            TimerBlock(fraction: 0.62, accent: t.focus, seconds: 932, clockSize: 64)
            HStack(spacing: 6) {
                FrostTile { TileText(key: "Today", value: Num.duration(minutes: 75, dim: t.dim), note: "3 focus") }
                FrostTile(flip: true) { TileText(key: "Next", value: Num.value("5", unit: " min", dim: t.dim), note: "short break") }
            }
            HStack(spacing: 8) {
                Button {} label: { Text("Pause") }.themedButton(.primary(t.focus))
                Button {} label: { Image(systemName: t.porcelain ? "forward" : "forward.fill") }.themedButton(.glass, fill: false)
            }
            HStack {
                Text("Space pauses"); Spacer()
                Image(systemName: "chart.bar.fill"); Image(systemName: "gearshape")
            }
            .font(.system(size: 12)).foregroundStyle(t.muted).padding(.horizontal, 8)
        }
        .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 16)
        .frame(width: 340)
        .themeCard(glow: t.focus)
    }

    private func settings(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupHeading(text: "Intervals")
            Well {
                WellRow(divider: false) { row("Focus") { DotStepper(value: .constant(25), range: 5...60, step: 5, unit: "min") } }
                WellRow { row("Short break") { DotStepper(value: .constant(5), range: 1...15, step: 1, unit: "min") } }
            }
            GroupHeading(text: "Breaks")
            Well {
                WellRow(divider: false) { Toggle("Heads-up 10 seconds before", isOn: .constant(true)).toggleStyle(ThemeSwitch()) }
                WellRow { Toggle("Start breaks automatically", isOn: .constant(false)).toggleStyle(ThemeSwitch()) }
                WellRow { row("Appearance") { ChipPicker(selection: .constant(1), options: [(0, "Follow System"), (1, "Light"), (2, "Dark")]) } }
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Orb(tint: t.focus, size: 46) { Image(systemName: "bell").font(.system(size: 17, weight: .medium)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in 25 seconds").font(.system(size: 16, weight: .semibold)).foregroundStyle(t.fg)
                    Text("Wrapping up focus").font(.system(size: 13)).foregroundStyle(t.muted)
                }
            }
            TimerGraphic(style: .bar, fraction: 0.55, accent: t.brk, small: true).frame(height: 14)
            HStack(spacing: 8) {
                Button("+5 min") {}.themedButton(.glass, height: 36)
                Button("Skip Break") {}.themedButton(.glass, height: 36)
            }
        }
        .padding(18)
        .frame(width: 460)
        .themeCard(glow: t.focus)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack { Text(label); Spacer(minLength: 12); control() }
    }
}

/// The reference shots' own pieces (project pill, slider, switch, nav pill, notification rows, Send),
/// rebuilt from the Porcelain materials, to compare side by side with the reference.
@MainActor
final class PorcelainReferenceTests: XCTestCase {
    func testRenderReferenceBoard() throws {
        guard let dir = ProcessInfo.processInfo.environment["EKAGRA_SNAPSHOT_DIR"] else {
            throw XCTSkip("Set EKAGRA_SNAPSHOT_DIR to render the reference board.")
        }
        for dark in [false, true] {
            let r = ImageRenderer(content: ReferenceBoard(dark: dark))
            r.scale = 2
            let img = try XCTUnwrap(r.nsImage)
            let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(img.tiffRepresentation)))
            let url = URL(fileURLWithPath: dir).appendingPathComponent("porcelain-ref-\(dark ? "dark" : "light").png")
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
        }
    }
}

private struct ReferenceBoard: View {
    var dark: Bool
    var body: some View {
        let t = Theme.make(.porcelain, dark: dark, timer: nil)
        let p = Porcelain.palette(t)
        let navy = t.fg, sub = t.muted
        let cyan = Color(hex: 0x45BFD6), peach = Color(hex: 0xF0965A), lilac = Color(hex: 0xC97BE8)
        let green = Color(hex: 0x6FD36A), blue = Color(hex: 0x7AAACE)
        HStack(alignment: .top, spacing: 36) {
            // Shot 1
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 12) {
                    Orb(tint: cyan, size: 50) { Image(systemName: "folder").font(.system(size: 19, weight: .light)) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Active Project").font(.system(size: 15.5)).foregroundStyle(navy)
                        Text("Last update: 1 day ago").font(.system(size: 9.5)).foregroundStyle(sub)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .regular)).foregroundStyle(navy).padding(.trailing, 22)
                }
                .padding(.leading, 6).frame(width: 316, height: 62)
                .porcelainRaised(Capsule(), t, size: 62)
                ZStack(alignment: .leading) {
                    PorcelainRail(height: 6)
                    PorcelainKnob(tint: lilac).frame(width: 21, height: 34).offset(x: 255)
                }.frame(width: 316, height: 36)
                HStack(spacing: 0) {
                    ZStack(alignment: .trailing) {
                        HStack { Text("Off").font(.system(size: 12)).foregroundStyle(navy).padding(.leading, 17); Spacer() }
                            .frame(width: 96, height: 40).porcelainRaised(Capsule(), t, size: 40)
                        Orb(tint: green, size: 48, lit: true) { EmptyView() }.offset(x: 4)
                    }
                    Spacer()
                    HStack(spacing: 18) {
                        Image(systemName: "house").font(.system(size: 18, weight: .light))
                        Orb(tint: blue, size: 48) { Image(systemName: "plus").font(.system(size: 18, weight: .light)).foregroundStyle(navy) }
                        Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .light))
                    }
                    .foregroundStyle(navy)
                    .padding(.horizontal, 20).frame(height: 62)
                    .porcelainRaised(Capsule(), t, size: 62)
                }.frame(width: 316)
            }
            .padding(44).porcelainCard(RoundedRectangle(cornerRadius: 40, style: .continuous), t)

            // Shots 2 and 4
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 18) {
                    note(t, peach, "bell", "Reminder", "Standup meetup in 10 mins")
                    note(t, lilac, "waveform.path.ecg.rectangle", "Build Complete", "v1.2.0 deployed successfully")
                    note(t, cyan, "person.crop.circle", "Assigned", "@you in #Project")
                }
                // Shot 4: Send at the end of a field
                HStack {
                    Text("Message").font(.system(size: 13)).foregroundStyle(sub).padding(.leading, 20)
                    Spacer()
                    Text("Send").font(.system(size: 16, weight: .medium)).foregroundStyle(navy)
                        .frame(width: 150, height: 52)
                        .background(PorcelainButtonFace(height: 52, pressed: false))
                }
                .frame(width: 340)
                .background(Capsule().fill(p.trackFill.opacity(0.5))
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [p.trackRim.opacity(0.5), .white.opacity(t.dark ? 0.05 : 0.9)],
                                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1)))
                // Shot 3: traffic lights and a file row with a progress bar
                HStack(spacing: 8) {
                    ForEach([(Color(hex: 0xF31A22), "xmark"), (Color(hex: 0xFDC300), "minus"), (Color(hex: 0x10C84B), "arrow.up.left.and.arrow.down.right")], id: \.1) { c, icon in
                        Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Porcelain.mix(c, .black, 0.45))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(RadialGradient(colors: [Porcelain.mix(c, .white, 0.08), c], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 20)))
                            .shadow(color: c.opacity(0.35), radius: 6, y: 6)
                    }
                }
                .padding(.horizontal, 12).frame(height: 60).porcelainRaised(Capsule(), t, size: 60)
                HStack(spacing: 18) {
                    Orb(tint: Color(hex: 0xF070D0), size: 46) { Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 16)) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Montana Branding identity.pdf").font(.system(size: 13)).foregroundStyle(navy); Spacer(); Text("55%").font(.system(size: 11)).foregroundStyle(sub) }
                        TimerGraphic(style: .bar, fraction: 0.55, accent: Color(hex: 0x8CC8F0), small: true).frame(height: 8)
                        Text("7.5 MB of 15.3 MB").font(.system(size: 11)).foregroundStyle(sub)
                    }
                }
                .padding(16).frame(width: 340)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(LinearGradient(colors: [p.cardTop, p.cardBottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: p.shadow.opacity(t.dark ? 0.45 : 0.08), radius: 12, y: 7))
            }
            .padding(36).porcelainCard(RoundedRectangle(cornerRadius: 40, style: .continuous), t)
        }
        .padding(60)
        .background(PorcelainBackdrop(dark: dark))
        .environment(\.theme, t)
        .environment(\.porcelainBackdrop, false)
        .environment(\.colorScheme, t.scheme)
    }

    private func note(_ t: Theme, _ tint: Color, _ icon: String, _ title: String, _ subtitle: String) -> some View {
        let p = Porcelain.palette(t)
        let surface = LinearGradient(colors: [p.cardTop, p.cardBottom], startPoint: .top, endPoint: .bottom)
        return HStack(spacing: 16) {
            Orb(tint: tint, size: 50) { Image(systemName: icon).font(.system(size: 18, weight: .light)) }.padding(9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16)).foregroundStyle(t.fg)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(t.muted)
            }
            Spacer()
        }
        .frame(width: 340)
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(surface).frame(height: 62).padding(.leading, 34)
                Circle().fill(surface).frame(width: 72, height: 72)
            }
            .compositingGroup()
            .shadow(color: p.shadow.opacity(t.dark ? 0.45 : 0.08), radius: 12, y: 7)
        }
    }
}

/// The reference shots' backdrop: white in the top left, cool grey toward the bottom right.
private struct PorcelainBackdrop: View {
    var dark: Bool
    var body: some View {
        LinearGradient(stops: [.init(color: Color(hex: dark ? 0x2A2F37 : 0xFFFFFF), location: 0),
                               .init(color: Color(hex: dark ? 0x1A1E24 : 0xF0F3F6), location: 0.45),
                               .init(color: Color(hex: dark ? 0x101317 : 0xE1E6EB), location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
