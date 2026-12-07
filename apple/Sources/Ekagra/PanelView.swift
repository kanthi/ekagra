import EkagraCore
import SwiftUI

/// The panel that drops from the menu-bar item (left click), in the current theme.
struct PanelView: View {
    @ObservedObject var model: AppModel
    var openHistory: () -> Void
    var openSettings: () -> Void
    @State private var isEditingLabel = false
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
        return "Reset"
    }

    private var usesHardwareCTA: Bool {
        t.dark && (t.id == .aurora || t.id == .midnight)
    }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Pill(text: "\(model.kind.title) · \(model.roundText)" + (model.engine.isPaused ? " · paused" : ""), dot: accent)

                if isBreak {
                    Text("Look away. Stand up. Get some water.")
                        .font(.system(size: 14))
                        .foregroundStyle(t.muted)
                        .frame(height: 24)
                } else {
                    FocusLabelRow(label: $model.label, isEditing: $isEditingLabel)
                }
            }

            Ticking(clock: model.clock) {
                TimerBlock(fraction: model.fractionLeft, accent: accent, seconds: model.remaining, clockSize: 64)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(HistoryMath.clock(model.remaining)) left")
            }

            if usesHardwareCTA {
                HardwareMatrixButton(title: model.primaryTitle, isRunning: model.engine.isRunning, accent: accent) {
                    model.toggle()
                }
                .spaceShortcut(enabled: !isEditingLabel)
            } else {
                HStack(spacing: 8) {
                    Button { performReset() } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .themedButton(.glass, fill: false, iconOnly: true)
                    .disabled(!model.engine.canResetCycle)
                    .help(resetHelp)
                    .accessibilityLabel(model.engine.canRestart ? "Restart interval" : "Reset cycle")

                    Button { model.toggle() } label: { Text(model.primaryTitle) }
                        .themedButton(.orbGlass(accent))
                        .spaceShortcut(enabled: !isEditingLabel)

                    Button { model.skip() } label: { Image(systemName: t.porcelain ? "forward" : "forward.fill") }
                        .themedButton(.glass, fill: false, iconOnly: true)
                        .help(isBreak ? "Skip the break" : "Skip to the break")
                        .accessibilityLabel(isBreak ? "Skip the break" : "Skip to the break")
                }
            }

            // Floating Smoked-Glass Lens Dock (inspired by Image #1)
            HStack(spacing: 6) {
                if usesHardwareCTA {
                    SmokedGlassDock {
                        if model.engine.canDelay && !isBreak {
                            DockTextButton(title: "+5m", highlighted: true,
                                           help: "Add 5 minutes (\(TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak) left)") {
                                model.delay()
                            }
                        }
                        DockIconButton(systemName: "arrow.counterclockwise", help: resetHelp,
                                       disabled: !model.engine.canResetCycle) {
                            performReset()
                        }
                        DockIconButton(systemName: "forward.fill",
                                       help: isBreak ? "Skip the break" : "Skip to the break") {
                            model.skip()
                        }
                        DockIconButton(systemName: "chart.bar.fill", help: "History", action: openHistory)
                        DockIconButton(systemName: "gearshape", help: "Settings", action: openSettings)
                    }
                } else {
                    if model.engine.canDelay && !isBreak {
                        PanelDelayPill(left: TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak) {
                            model.delay()
                        }
                    }
                    Text("Space pauses")
                        .font(.system(size: 12))
                        .foregroundStyle(t.muted)
                    Spacer()
                    SmokedGlassDock {
                        DockIconButton(systemName: "chart.bar.fill", help: "History", action: openHistory)
                        DockIconButton(systemName: "gearshape", help: "Settings", action: openSettings)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 14)
        .frame(width: 340)
        .themeCard(glow: accent)
        .padding(36) // room for the shadow
    }

    private func performReset() {
        if NSEvent.modifierFlags.contains(.option) || !model.engine.canRestart {
            model.resetCycle()
        } else {
            model.restart()
        }
    }
}

/// Floating smoked-glass lens capsule dock (inspired by Image #1).
private struct SmokedGlassDock<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var t

    var body: some View {
        HStack(spacing: 3) { content }
            .padding(3.5)
            .background {
                if t.porcelain {
                    Color.clear.porcelainRaised(Capsule(), t, lift: 0.45, size: 36)
                } else if t.studioGlass {
                    StudioGlassSurface(shape: Capsule(), highlighted: false, tint: t.glass)
                } else if t.id == .highContrast || t.id == .ink {
                    Capsule().fill(t.glass).overlay(Capsule().strokeBorder(t.rim2, lineWidth: t.id == .highContrast ? 1.5 : 1))
                } else {
                    Capsule()
                        .fill(Color.white.opacity(t.dark ? 0.07 : 0.14))
                        .overlay(
                            Capsule().strokeBorder(
                                LinearGradient(colors: [.white.opacity(t.dark ? 0.28 : 0.55), .white.opacity(0.08)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1
                            )
                        )
                        .shadow(color: .black.opacity(t.dark ? 0.34 : 0.12), radius: 8, y: 4)
                }
            }
    }
}

private struct DockTextButton: View {
    var title: String
    var highlighted = false
    var help: String
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.theme) private var t

    var body: some View {
        let lit = highlighted || hovering
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(lit ? t.fg : t.muted)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background {
                    if lit {
                        Capsule()
                            .fill(LinearGradient(colors: [.white.opacity(hovering ? 0.24 : 0.16), .white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.32), lineWidth: 0.9))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct DockIconButton: View {
    var systemName: String
    var help: String
    var disabled = false
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.theme) private var t

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(hovering ? t.fg : t.muted)
                .frame(width: 30, height: 30)
                .background {
                    if hovering && !disabled {
                        Circle()
                            .fill(LinearGradient(colors: [.white.opacity(t.dark ? 0.22 : 0.45), .white.opacity(0.06)],
                                                 startPoint: .top, endPoint: .bottom))
                            .overlay(Circle().strokeBorder(.white.opacity(t.dark ? 0.32 : 0.65), lineWidth: 0.9))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private extension View {
    @ViewBuilder
    func spaceShortcut(enabled: Bool) -> some View {
        if enabled {
            keyboardShortcut(.space, modifiers: [])
        } else {
            self
        }
    }
}

/// Inline click-to-edit focus intention line under the status pill.
private struct FocusLabelRow: View {
    @Binding var label: String
    @Binding var isEditing: Bool
    @State private var draft = ""
    @State private var hovering = false
    @FocusState private var focused: Bool
    @Environment(\.theme) private var t

    var body: some View {
        Group {
            if isEditing {
                HStack(spacing: 6) {
                    TextField("Focus label…", text: $draft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(t.fg)
                        .multilineTextAlignment(.center)
                        .focused($focused)
                        .onAppear { DispatchQueue.main.async { focused = true } }
                        .onSubmit { commit() }
                        .onExitCommand { cancel() }
                        .onChange(of: focused) { _, nowFocused in
                            if !nowFocused && isEditing { commit() }
                        }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: 230, minHeight: 24, maxHeight: 24)
                .background(t.glass, in: Capsule())
                .overlay(Capsule().strokeBorder(t.controlColor.opacity(0.6), lineWidth: 1))
            } else {
                HStack(spacing: 5) {
                    Button {
                        draft = label
                        isEditing = true
                        DispatchQueue.main.async { focused = true }
                    } label: {
                        HStack(spacing: 5) {
                            if label.isEmpty {
                                Image(systemName: "tag")
                                    .font(.system(size: 10.5))
                                Text("Add focus label…")
                            } else {
                                Text("“\(label)”")
                                    .lineLimit(1)
                            }
                        }
                        .font(.system(size: 12.5, weight: label.isEmpty ? .regular : .medium))
                        .foregroundStyle(label.isEmpty ? (hovering ? t.muted : t.dim) : t.fg.opacity(0.86))
                    }
                    .buttonStyle(.plain)

                    if !label.isEmpty && hovering {
                        Button {
                            label = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(t.muted)
                        }
                        .buttonStyle(.plain)
                        .help("Clear focus label")
                        .accessibilityLabel("Clear focus label")
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    if hovering {
                        Capsule().fill(t.glass)
                    }
                }
                .contentShape(Capsule())
                .onHover { hovering = $0 }
                .help(label.isEmpty ? "Click to name this focus stretch" : "Click to edit focus label")
            }
        }
        .frame(height: 24)
    }

    private func commit() {
        label = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
    }

    private func cancel() {
        isEditing = false
    }
}

/// Subtle +5m action pill in the panel footer so extending focus doesn't require right-clicking.
private struct PanelDelayPill: View {
    var left: Int
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.theme) private var t

    var body: some View {
        Button(action: action) {
            Text("+5m")
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(hovering ? t.fg : t.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(hovering ? t.row : t.glass, in: Capsule())
                .overlay(Capsule().strokeBorder(t.rim2, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Add 5 minutes (\(left) left)")
        .accessibilityLabel("Add 5 minutes")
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
    /// SF Symbol shown when rendering a system menu.
    var symbol: String?
    var action: (() -> Void)?
    var separatorAfter = false
}

/// The right-click drop-down, drawn in the theme.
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
                    TimerGraphic(style: t.timer.strip, fraction: model.fractionLeft, accent: accent, small: true)
                        .equatable()
                        .frame(height: 22)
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
                        if t.porcelain { Color.clear.porcelainRaised(shape, t, lift: 0.5) }
                        else if t.studioGlass { StudioGlassSurface(shape: shape, highlighted: true, tint: t.row) }
                        else { shape.fill(t.row) }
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
