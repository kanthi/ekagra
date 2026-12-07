import EkagraCore
import SwiftUI

/// The Prism Bento panel that drops from the menu-bar item (left click).
struct PanelView: View {
    @ObservedObject var model: AppModel
    var openHistory: () -> Void
    var openSettings: () -> Void
    @Environment(\.theme) private var t

    private var isBreak: Bool { model.kind.isBreak }
    private var accent: Color { t.accent(isBreak) }

    private var resetHelp: String {
        if model.engine.canRestart {
            return "Restart interval (⌥-click resets cycle)"
        }
        if model.engine.canResetCycle {
            return "Reset cycle to Focus 1 of \(model.settings.roundsBeforeLongBreak)"
        }
        return "Restart"
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Pill(
                    text: "\(model.kind.title) · \(model.roundText)" + (model.engine.isPaused ? " · paused" : ""),
                    dot: accent
                )
                Spacer(minLength: 8)
                Text("Space")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(t.muted)
            }

            if isBreak {
                Text("Look away. Stand up. Get some water.")
                    .font(.system(size: 13))
                    .foregroundStyle(t.muted)
                    .frame(height: 26)
            }

            // Hero Prism Bento container with Spectral Dual-Ring Halo Circle
            Ticking(clock: model.clock) {
                TimerBlock(
                    fraction: model.fractionLeft,
                    accent: accent,
                    seconds: model.remaining,
                    clockSize: 56
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(HistoryMath.clock(model.remaining)) left")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background {
                PrismBentoSurface(
                    shape: RoundedRectangle(cornerRadius: 24, style: .continuous),
                    isBreak: isBreak
                )
            }

            // Controls: Spherical lens Reset + Glass-Glow Primary CTA + Spherical lens Skip
            HStack(spacing: 8) {
                Button { performReset() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .themedButton(.glass, height: 42, fill: false, iconOnly: true)
                .disabled(!model.engine.canResetCycle)
                .help(resetHelp)
                .accessibilityLabel(model.engine.canRestart ? "Restart interval" : "Reset cycle")

                Button { model.toggle() } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(accent.opacity(t.dark ? 0.28 : 0.22))
                                .overlay(Circle().strokeBorder(accent, lineWidth: 1))
                            Image(systemName: model.engine.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(t.ctaInk(for: accent))
                        }
                        .frame(width: 21, height: 21)

                        Text(model.primaryTitle)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .opacity(0.55)
                    }
                }
                .themedButton(.orbGlass(accent), height: 42)
                .keyboardShortcut(.space, modifiers: [])

                Button { model.skip() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .themedButton(.glass, height: 42, fill: false, iconOnly: true)
                .help(isBreak ? "Skip the break" : "Skip to the break")
                .accessibilityLabel(isBreak ? "Skip the break" : "Skip to the break")
            }

            // Footer: +5m lens pill + hint + History / Settings lens circles
            HStack(spacing: 8) {
                if model.engine.canDelay && !isBreak {
                    PanelDelayPill(left: TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak) {
                        model.delay()
                    }
                }
                Text("Space pauses")
                    .font(.system(size: 11.5))
                    .foregroundStyle(t.muted)
                Spacer()
                Button(action: openHistory) {
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .themedButton(.glass, height: 28, fill: false, iconOnly: true)
                .help("History")
                .accessibilityLabel("History")

                Button(action: openSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .themedButton(.glass, height: 28, fill: false, iconOnly: true)
                .help("Settings")
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 2)
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
        .frame(width: 344)
        .themeCard(glow: accent, radius: 32)
        .padding(36)
    }

    private func performReset() {
        if NSEvent.modifierFlags.contains(.option) || !model.engine.canRestart {
            model.resetCycle()
        } else {
            model.restart()
        }
    }
}

/// Subtle +5m lens pill in the panel footer.
private struct PanelDelayPill: View {
    var left: Int
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.theme) private var t

    var body: some View {
        Button(action: action) {
            Text("+5m")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(t.fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    t.bentoBg.opacity(hovering ? 1.4 : 1),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(hovering ? t.focus.opacity(0.6) : t.rim2, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Add 5 minutes (\(left) left)")
        .accessibilityLabel("Add 5 minutes, \(left) left")
    }
}

/// One line in the drop-down menu.
struct MenuLine: Identifiable {
    let id = UUID()
    var title: String
    var shortcut: String = ""
    var hint: String = ""
    var key: Character?
    var enabled = true
    var symbol: String?
    var action: (() -> Void)?
    var separatorAfter = false
}

/// The right-click drop-down in Prism Bento glass with a compact Halo Circle header badge.
struct MenuView: View {
    @ObservedObject var model: AppModel
    var lines: [MenuLine]
    var close: () -> Void
    @State private var selected: Int?
    @FocusState private var focused: Bool
    @Environment(\.theme) private var t

    private var accent: Color { t.accent(model.kind.isBreak) }
    private var actionable: [Int] { lines.indices.filter { lines[$0].action != nil && lines[$0].enabled } }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Compact Prism Bento header with 44pt Halo Circle (no bar or dot strip)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(accent).frame(width: 6.5, height: 6.5)
                            .shadow(color: t.glow > 0 ? accent : .clear, radius: 4)
                        Text("\(model.kind.title) · \(model.roundText)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(t.muted)
                    }
                    Ticking(clock: model.clock) {
                        ClockText(seconds: model.remaining, size: 26, accent: accent, suffix: " left")
                    }
                }
                Spacer(minLength: 4)
                Ticking(clock: model.clock) {
                    HaloCircle(fraction: model.fractionLeft, accent: accent, compact: true)
                        .equatable()
                        .frame(width: 44, height: 44)
                }
            }
            .padding(12)
            .background {
                PrismBentoSurface(
                    shape: RoundedRectangle(cornerRadius: 18, style: .continuous),
                    isBreak: model.kind.isBreak
                )
            }
            .padding(.bottom, 4)

            ForEach(lines.indices, id: \.self) { i in
                let line = lines[i]
                let on = selected == i
                let rowShape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                HStack(spacing: 8) {
                    if let sym = line.symbol {
                        Image(systemName: sym)
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 14)
                            .opacity(on ? 0.95 : 0.72)
                    }
                    Text(line.title)
                    Spacer(minLength: 14)
                    Text(line.shortcut.isEmpty ? line.hint : line.shortcut)
                        .font(.system(size: 11.5))
                        .foregroundStyle(on ? t.ctaInk(for: accent).opacity(0.78) : t.muted)
                }
                .font(.system(size: line.action == nil ? 12 : 13, weight: on ? .medium : .regular))
                .foregroundStyle(on ? t.ctaInk(for: accent) : (line.action == nil || !line.enabled ? t.muted : t.fg))
                .padding(.horizontal, 10).padding(.vertical, 6.5)
                .background {
                    if on {
                        ZStack {
                            rowShape.fill(accent.opacity(t.dark ? 0.24 : 0.18))
                            rowShape.fill(Color.white.opacity(t.dark ? 0.06 : 0.22))
                        }
                        .overlay(rowShape.strokeBorder(accent.opacity(t.dark ? 0.56 : 0.52), lineWidth: 1))
                        .shadow(color: accent.opacity(t.glow > 0 ? 0.28 : 0), radius: 8)
                    }
                }
                .contentShape(Rectangle())
                .onHover { inside in
                    if inside, line.action != nil, line.enabled { selected = i }
                    else if selected == i { selected = nil }
                }
                .onTapGesture { choose(i) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(line.action == nil ? [] : .isButton)
                if line.separatorAfter { separator }
            }
        }
        .padding(10)
        .frame(width: 288)
        .themeCard(glow: accent, radius: 26, glowY: 0.14)
        .padding(36)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return) { if let s = selected { choose(s) }; return .handled }
        .onKeyPress(.escape) { close(); return .handled }
        .onKeyPress { press in
            guard press.modifiers.contains(.command), let ch = press.characters.first,
                  let i = lines.firstIndex(where: { $0.key == ch && $0.enabled && $0.action != nil }) else { return .ignored }
            choose(i)
            return .handled
        }
    }

    private var separator: some View {
        Rectangle().fill(t.divider).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
    }

    private func move(_ d: Int) {
        let a = actionable
        guard !a.isEmpty else { return }
        if let s = selected, let pos = a.firstIndex(of: s) {
            selected = a[(pos + d + a.count) % a.count]
        } else {
            selected = d > 0 ? a.first : a.last
        }
    }

    private func choose(_ i: Int) {
        let line = lines[i]
        guard line.enabled, let action = line.action else { return }
        close()
        action()
    }
}
