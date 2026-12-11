import EkagraCore
import SwiftUI

/// The Prism Bento panel that drops from the menu-bar item (left click).
struct PanelView: View {
    @ObservedObject var model: AppModel
    var openHistory: () -> Void
    var openSettings: () -> Void
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var waveStart: Date?
    @State private var waveKind: BreakWaveKind = .breakFinish
    @State private var waveActive = false
    @State private var waveStopWork: DispatchWorkItem?
    @State private var hoveringControls = false
    @State private var hoveringPill = false

    private var isBreak: Bool { model.kind.isBreak }
    private var accent: Color { t.accent(isBreak) }
    private var alwaysVisible: Bool { t.highContrast || NSWorkspace.shared.isVoiceOverEnabled }
    private var controlsAwake: Bool { hoveringControls || alwaysVisible }
    private var pillAwake: Bool { hoveringPill || hoveringControls || alwaysVisible }

    private var resetHelp: String {
        if model.engine.canRestart {
            return "Restart interval (⌥-click resets cycle)"
        }
        if model.engine.canResetCycle {
            return "Reset cycle to Focus 1 of \(model.settings.roundsBeforeLongBreak)"
        }
        return "Restart"
    }

    private var spaceHint: String {
        switch model.engine.phase {
        case .ready: return "Space starts"
        case .running: return "Space pauses"
        case .paused: return "Space resumes"
        case .overtime: return "Space takes break"
        }
    }

    private var statusPillText: String {
        let base = "\(model.kind.title) · \(model.roundText)"
        if model.isOvertime { return base + " · overtime" }
        if model.breakDeferredForCall { return base + " · call active" }
        if model.pausedForIdle { return base + " · away" }
        if model.engine.isPaused { return base + " · paused" }
        return base
    }

    private var primarySymbol: String {
        if model.isOvertime { return "cup.and.saucer.fill" }
        return model.engine.isRunning ? "pause.fill" : "play.fill"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(34, t.radius), style: .continuous)
        let awake = controlsAwake
        let pillRevealed = pillAwake
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !waveActive)) { timeline in
            let progress = currentProgress(at: timeline.date)
            let pal = BreakWave.palette(for: waveKind)
            let elastic = progress.map { BreakWave.cardElastic(at: $0) } ?? BreakWave.CardElastic.identity

            VStack(spacing: 14) {
                HStack {
                    Pill(
                        text: statusPillText,
                        dot: accent,
                        ghostSynced: true,
                        revealed: pillRevealed
                    )
                    Spacer(minLength: 8)
                    if model.settings.soundscape != .off {
                        Button {
                            model.toggleSoundscapeMute()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: model.soundscapeMuted ? "speaker.slash" : "waveform")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(model.settings.soundscape.title)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(pillRevealed ? t.fg.opacity(0.85) : t.fg.opacity(0.24))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill(
                                    pillRevealed
                                        ? (model.soundscapeMuted ? t.bentoBg : t.brk.opacity(t.dark ? 0.16 : 0.14))
                                        : Color.white.opacity(t.dark ? 0.02 : 0.10)
                                )
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    pillRevealed
                                        ? (model.soundscapeMuted ? t.rim2 : t.brk.opacity(0.45))
                                        : Color.white.opacity(t.dark ? 0.07 : 0.28),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .help(model.soundscapeMuted ? "Unmute \(model.settings.soundscape.title)" : "Mute \(model.settings.soundscape.title)")
                    }
                }
                .contentShape(Rectangle())
                .onHover { hoveringPill = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: pillRevealed)
                .swellTier(yPosition: 0.12, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.45)

                // Hero Spectral Dual-Ring Halo Circle floating directly on the crystal glass panel
                Ticking(clock: model.clock) {
                    let over = model.isOvertime
                    let ringSubtitle: String? = {
                        if over { return "Overtime" }
                        if model.settings.sessionTagsEnabled && !model.activeSessionTag.isEmpty {
                            return model.activeSessionTag
                        }
                        return nil
                    }()
                    TimerBlock(
                        fraction: over ? 1.0 : model.fractionLeft,
                        accent: accent,
                        seconds: over ? model.overtimeElapsed : model.remaining,
                        clockSize: 78,
                        scale: 1.34,
                        prefix: over ? "+" : nil,
                        subtitle: ringSubtitle
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(over
                        ? "Overtime \(HistoryMath.clock(model.overtimeElapsed))"
                        : "\(HistoryMath.clock(model.remaining)) left")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .swellTier(yPosition: 0.50, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.55)

                // Optional Track 3 Whisper Tag & 1-Line Intention bar (strictly hidden when OFF)
                if model.settings.sessionTagsEnabled {
                    PanelSessionTagBar(model: model, awake: awake)
                        .swellTier(yPosition: 0.66, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.40)
                }

                // Controls + Footer zone: almost invisible at rest, blooms to 100% when hovering controls
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Button {
                            performReset()
                            triggerWave(isBreak: model.kind.isBreak)
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 13.5, weight: .medium))
                        }
                        .themedButton(.glass, height: 42, fill: false, iconOnly: true)
                        .disabled(!model.engine.canResetCycle)
                        .help(resetHelp)
                        .accessibilityLabel(model.engine.canRestart ? "Restart interval" : "Reset cycle")

                        Button {
                            model.toggle()
                            triggerWave(isBreak: model.kind.isBreak)
                        } label: {
                            HStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(accent.opacity(t.dark ? 0.28 : 0.22))
                                        .overlay(Circle().strokeBorder(accent, lineWidth: 1))
                                    Image(systemName: primarySymbol)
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

                        Button {
                            model.skip()
                            triggerWave(isBreak: model.kind.isBreak)
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 13.5, weight: .medium))
                        }
                        .themedButton(.glass, height: 42, fill: false, iconOnly: true)
                        .help(isBreak ? "Skip the break" : "Skip to the break")
                        .accessibilityLabel(isBreak ? "Skip the break" : "Skip to the break")
                    }
                    .swellTier(yPosition: 0.78, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.45)

                    HStack(spacing: 8) {
                        if model.engine.canDelay && !isBreak {
                            PanelDelayPill(left: TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak) {
                                model.delay()
                                triggerWave(isBreak: false)
                            }
                        }
                        Text(spaceHint)
                            .font(.system(size: 11))
                            .foregroundStyle(t.fg)
                            .opacity(awake ? 0.56 : 0.45)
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
                    .swellTier(yPosition: 0.92, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.35)
                }
                .compositingGroup()
                .opacity(awake ? 1.0 : 0.14)
                .saturation(awake ? 1.0 : 0.30)
                .contentShape(Rectangle())
                .onHover { hoveringControls = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: awake)
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)
            .frame(width: 356)
            .themeCard(glow: accent, radius: 34)
            .overlay {
                if let p = progress {
                    BreakWaveCardEffect(progress: p, kind: waveKind, shape: shape, lightMode: !t.dark)
                }
            }
            .scaleEffect(x: 1 + (elastic.scaleX - 1) * 0.45, y: 1 + (elastic.scaleY - 1) * 0.45, anchor: .bottom)
            .offset(y: elastic.offsetY * 0.45)
            .padding(36)
        }
        .onDisappear {
            waveStopWork?.cancel()
            waveStopWork = nil
            waveActive = false
        }
    }

    private func currentProgress(at date: Date) -> Double? {
        guard waveActive, let start = waveStart else { return nil }
        let p = date.timeIntervalSince(start) / BreakWave.panelDuration
        guard p >= 0, p <= 1 else { return nil }
        return p
    }

    private func triggerWave(isBreak: Bool) {
        guard !reduceMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        waveStopWork?.cancel()
        waveKind = isBreak ? .breakStart : .breakFinish
        waveStart = Date()
        waveActive = true
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { waveActive = false }
        }
        waveStopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + BreakWave.panelDuration + 0.08, execute: work)
    }

    private func performReset() {
        if NSEvent.modifierFlags.contains(.option) || !model.engine.canRestart {
            model.resetCycle()
        } else {
            model.restart()
        }
    }
}

/// Optional opt-in 1A whisper tag pills and 1-line intention bar on the Start Panel.
private struct PanelSessionTagBar: View {
    @ObservedObject var model: AppModel
    var awake: Bool
    @State private var hoveringBar = false
    @FocusState private var fieldFocused: Bool
    @Environment(\.theme) private var t

    private var visible: Bool { hoveringBar || fieldFocused || awake || !model.sessionIntention.isEmpty || !model.activeSessionTag.isEmpty }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 5) {
                ForEach(SessionTagFormatter.presetTags, id: \.self) { tag in
                    let active = model.activeSessionTag == tag
                    Button {
                        model.activeSessionTag = active ? "" : tag
                    } label: {
                        Text(tag)
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .monospaced))
                            .foregroundStyle(active ? t.ctaInk(for: t.focus) : t.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(
                                    active
                                        ? t.focus.opacity(t.dark ? 0.24 : 0.20)
                                        : (t.dark ? Color.white.opacity(0.04) : Color.white.opacity(0.32))
                                )
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    active
                                        ? t.focus.opacity(0.55)
                                        : (t.dark ? Color.white.opacity(0.11) : Color.white.opacity(0.70)),
                                    lineWidth: 1
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            TextField("1-line focus intention (optional)", text: $model.sessionIntention)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(t.fg)
                .multilineTextAlignment(.center)
                .focused($fieldFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(t.dark ? Color.black.opacity(0.28) : Color.white.opacity(0.45))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            fieldFocused
                                ? t.focus.opacity(0.55)
                                : (t.dark ? Color.white.opacity(0.10) : Color.black.opacity(0.09)),
                            lineWidth: 1
                        )
                )
                .onSubmit { fieldFocused = false }
        }
        .compositingGroup()
        .opacity(visible ? 1.0 : 0.36)
        .onHover { hoveringBar = $0 }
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
                        if model.isOvertime {
                            ClockText(seconds: model.overtimeElapsed, size: 26, accent: accent, prefix: "+", suffix: " over")
                        } else {
                            ClockText(seconds: model.remaining, size: 26, accent: accent, suffix: " left")
                        }
                    }
                }
                Spacer(minLength: 4)
                Ticking(clock: model.clock) {
                    HaloCircle(fraction: model.isOvertime ? 1.0 : model.fractionLeft, accent: accent, compact: true, dark: t.dark, highContrast: t.highContrast)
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
