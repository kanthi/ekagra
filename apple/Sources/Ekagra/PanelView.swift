import EkagraCore
import SwiftUI

/// The panel that drops from the menu-bar item (left click), in the current theme.
struct PanelView: View {
    @ObservedObject var model: AppModel
    var openHistory: () -> Void
    var openSettings: () -> Void
    @Environment(\.theme) private var t

    private var isBreak: Bool { model.kind.isBreak }
    private var accent: Color { t.accent(isBreak) }

    var body: some View {
        VStack(spacing: 14) {
            Pill(text: "\(model.kind.title) · \(model.roundText)" + (model.engine.isPaused ? " · paused" : ""), dot: accent)

            if isBreak {
                Text("Look away. Stand up. Get some water.")
                    .font(.system(size: 15)).foregroundStyle(t.muted)
            } else {
                TextField("What is this stretch for?", text: $model.label)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 15))
                    .foregroundStyle(t.fg.opacity(0.85))
                    .padding(.horizontal, 12)
            }

            Ticking(clock: model.clock) {
                TimerBlock(fraction: model.fractionLeft, accent: accent, seconds: model.remaining, clockSize: 64)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(HistoryMath.clock(model.remaining)) left")
            }

            HStack(spacing: 6) {
                FrostTile(cool: isBreak) {
                    TileText(key: "Today", value: Num.duration(minutes: model.today.minutes, dim: t.dim),
                             note: "\(model.today.focusCount) focus")
                }
                FrostTile(flip: true, cool: isBreak) {
                    TileText(key: "Next", value: Num.value("\(model.nextMinutes)", unit: " min", dim: t.dim), note: model.nextTitle)
                }
            }

            HStack(spacing: 8) {
                Button { model.toggle() } label: { Text(model.primaryTitle).frame(maxWidth: t.native ? .infinity : nil) }
                    .themedButton(.primary(accent))
                    .keyboardShortcut(.space, modifiers: [])
                Button { model.skip() } label: { Image(systemName: t.porcelain ? "forward" : "forward.fill") }
                    .themedButton(.glass, fill: false)
                    .help(isBreak ? "Skip the break" : "Skip to the break")
                    .accessibilityLabel(isBreak ? "Skip the break" : "Skip to the break")
            }

            HStack {
                Text(model.engine.canDelay && !isBreak ? "Space pauses · +5 min in the menu" : "Space pauses")
                Spacer()
                Button(action: openHistory) { Image(systemName: "chart.bar.fill") }.buttonStyle(.plain).help("History").accessibilityLabel("History")
                Button(action: openSettings) { Image(systemName: "gearshape") }.buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
            }
            .font(.system(size: 12))
            .foregroundStyle(t.muted)
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 16)
        .frame(width: 340)
        .themeCard(glow: accent)
        .padding(36) // room for the shadow
    }
}

/// One line in the drop-down.
struct MenuLine: Identifiable {
    let id = UUID()
    var title: String
    /// Keyboard shortcut shown at the trailing edge, e.g. "⌘," or a global "⌃⌥Space".
    var shortcut: String = ""
    /// A short note instead of a shortcut, e.g. "2 left".
    var hint: String = ""
    var key: Character?
    var enabled = true
    /// SF Symbol shown in the system menu (Apple Glass).
    var symbol: String?
    var action: (() -> Void)?
    var separatorAfter = false
}

/// The right-click drop-down, drawn in the theme instead of the system menu (Apple Glass uses the real one).
/// Arrow keys move, Return chooses, Esc closes; ⌘-shortcuts work while it is open.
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
            VStack(alignment: .leading, spacing: 6) {
                Pill(text: "\(model.kind.title) · \(model.roundText)", dot: accent)
                Ticking(clock: model.clock) {
                    ClockText(seconds: model.remaining, size: 34, accent: accent, suffix: " left")
                }
                if !model.label.isEmpty, !model.kind.isBreak {
                    Text("“\(model.label)”").font(.system(size: 13)).foregroundStyle(t.muted).lineLimit(1)
                }
                Ticking(clock: model.clock) {
                    TimerGraphic(style: t.timer.strip, fraction: model.fractionLeft, accent: accent, small: true).frame(height: 22)
                }
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            separator

            ForEach(lines.indices, id: \.self) { i in
                let line = lines[i]
                let on = selected == i
                HStack {
                    Text(line.title)
                    Spacer(minLength: 16)
                    Text(line.shortcut.isEmpty ? line.hint : line.shortcut).font(.system(size: 12)).foregroundStyle(on ? t.selectedFg.opacity(0.75) : t.muted)
                }
                .font(.system(size: line.action == nil ? 13 : 14))
                .foregroundStyle(on ? t.selectedFg : (line.action == nil || !line.enabled ? t.muted : t.fg))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background {
                    if on {
                        let shape = RoundedRectangle(cornerRadius: min(12, t.tileRadius), style: .continuous)
                        if t.porcelain { Color.clear.porcelainRaised(shape, t, lift: 0.5) } else { shape.fill(t.row) }
                    }
                }
                .contentShape(Rectangle())
                .onHover { inside in if inside, line.action != nil, line.enabled { selected = i } else if selected == i { selected = nil } }
                .onTapGesture { choose(i) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(line.action == nil ? [] : .isButton)
                if line.separatorAfter { separator }
            }
        }
        .padding(10)
        .frame(width: 290)
        .themeCard(glow: accent, radius: 26, glowY: 0.12)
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
        Rectangle().fill(t.rim2).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 5)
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
