import AppKit
import Combine
import EkagraCore
import SwiftUI

/// The full-screen break: a blurred glass layer on every display. Esc hides it; the break keeps running.
@MainActor
final class BreakOverlayController {
    private let model: AppModel
    private var windows: [OverlayWindow] = []
    private var exitingWindows: [OverlayWindow] = []
    private var exitWork: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()

    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &bag)
        LookStore.shared.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async { self?.updateAppearances() }
            }
            .store(in: &bag)
    }

    private func updateAppearances() {
        let a = NSAppearance(named: LookStore.shared.isDark ? .darkAqua : .aqua)
        for w in windows { w.blurView.appearance = a }
        for w in exitingWindows { w.blurView.appearance = a }
    }

    func sync() {
        if model.overlayVisible {
            if windows.isEmpty { rebuild() }
        } else if !windows.isEmpty {
            tearDown(animatedWave: true)
        }
    }

    private func rebuild() {
        tearDown(animatedWave: false)
        guard model.overlayVisible else { return }
        let fadeIn: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.22
        for (i, screen) in NSScreen.screens.enumerated() {
            let w = OverlayWindow(screen: screen, primary: i == 0, model: model)
            w.onEscape = { [weak self] in self?.model.hideOverlay() }
            windows.append(w)
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = fadeIn; w.animator().alphaValue = 1 }
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    private func closeExitingImmediately() {
        exitWork?.cancel()
        exitWork = nil
        let stale = exitingWindows
        exitingWindows = []
        for w in stale { w.close() }
    }

    private func tearDown(animatedWave: Bool) {
        closeExitingImmediately()
        let old = windows
        windows = []
        guard !old.isEmpty else { return }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animatedWave && !reduceMotion {
            let exitKind: BreakWaveKind = model.engine.kind.isBreak ? .breakStart : .breakFinish
            exitingWindows = old
            for w in old {
                w.ignoresMouseEvents = true
                w.exitSignal.exitKind = exitKind
            }
            let fadeDelay: TimeInterval = 0.30
            let fadeOut: TimeInterval = 0.54
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    for w in old {
                        NSAnimationContext.runAnimationGroup({ $0.duration = fadeOut; w.animator().alphaValue = 0 }, completionHandler: {
                            MainActor.assumeIsolated {
                                w.close()
                                self.exitingWindows.removeAll { $0 === w }
                            }
                        })
                    }
                }
            }
            exitWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeDelay, execute: work)
        } else {
            let fadeOut: TimeInterval = reduceMotion ? 0.05 : 0.25
            for w in old {
                w.ignoresMouseEvents = true
                NSAnimationContext.runAnimationGroup({ $0.duration = fadeOut; w.animator().alphaValue = 0 }, completionHandler: {
                    MainActor.assumeIsolated { w.close() }
                })
            }
        }
    }
}

@MainActor
final class BreakOverlayExitSignal: ObservableObject {
    @Published var exitKind: BreakWaveKind?
}

final class OverlayWindow: NSWindow {
    var onEscape: (() -> Void)?
    let blurView: NSVisualEffectView
    let exitSignal: BreakOverlayExitSignal

    @MainActor
    init(screen: NSScreen, primary: Bool, model: AppModel) {
        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: screen.frame.size))
        let signal = BreakOverlayExitSignal()
        self.blurView = blur
        self.exitSignal = signal
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        isOpaque = false
        backgroundColor = .clear
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false

        blur.material = .fullScreenUI
        blur.appearance = NSAppearance(named: LookStore.shared.isDark ? .darkAqua : .aqua)
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.autoresizingMask = [.width, .height]
        let host = NSHostingView(rootView: ThemeRoot { BreakView(model: model, showControls: primary, exitSignal: signal) })
        host.frame = blur.bounds
        host.autoresizingMask = [.width, .height]
        blur.addSubview(host)
        contentView = blur
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}

struct BreakView: View {
    @ObservedObject var model: AppModel
    var showControls: Bool
    @ObservedObject var exitSignal: BreakOverlayExitSignal
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var waveStart: Date?
    @State private var waveKind: BreakWaveKind = .breakStart
    @State private var waveDuration: TimeInterval = BreakWave.duration
    @State private var waveActive = false
    @State private var lastState: AppModel.OverlayState?
    @State private var frozenState: AppModel.OverlayState?
    @State private var waveStopWork: DispatchWorkItem?
    @State private var hoveringCard = false

    private var state: AppModel.OverlayState { frozenState ?? model.overlayState }
    private var isOver: Bool { state == .over }
    private var glow: Color { isOver ? t.focus : t.brk }
    private var controlsAwake: Bool { hoveringCard || t.highContrast || NSWorkspace.shared.isVoiceOverEnabled }
    private var breathingActive: Bool {
        guard model.settings.breathingBreakHalo, !isOver else { return false }
        if case .running = state { return true }
        if case .waiting = state { return true }
        return false
    }

    var body: some View {
        let animateTimeline = waveActive || (breathingActive && !reduceMotion)
        let interval: TimeInterval = waveActive ? (1.0 / 60.0) : (1.0 / 30.0)
        TimelineView(.animation(minimumInterval: interval, paused: !animateTimeline)) { timeline in
            let waveProgress = currentProgress(at: timeline.date)
            let breath = breathingState(at: timeline.date)
            ZStack {
                t.veil.ignoresSafeArea()
                if t.glow > 0 {
                    RadialGradient(
                        colors: [glow.opacity((t.dark ? 0.18 : 0.16) * (breathingActive ? (0.85 + 0.30 * breath.amount) : 1.0)), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 460
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
                if let p = waveProgress {
                    BreakBackdropPulse(progress: p, kind: waveKind, accent: waveKind == .breakFinish ? t.focus : t.brk)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                if showControls {
                    wavedCard(progress: waveProgress, breath: breath)
                } else {
                    Ticking(clock: model.clock) {
                        ClockText(seconds: dialSeconds, size: 92, accent: glow)
                    }
                    .blur(radius: waveProgress.map { 6 * sin(min(1, $0 / 0.8) * .pi) } ?? 0)
                }
            }
        }
        .onAppear {
            lastState = state
            triggerWave(for: state)
        }
        .onChange(of: model.overlayState) { _, next in
            guard frozenState == nil, next != lastState else { return }
            lastState = next
            if next != .hidden { triggerWave(for: next) }
        }
        .onChange(of: exitSignal.exitKind) { _, kind in
            guard let kind else { return }
            if frozenState == nil { frozenState = lastState ?? model.overlayState }
            triggerWave(kind: kind, duration: BreakWave.exitDuration)
        }
        .onDisappear {
            waveStopWork?.cancel()
            waveStopWork = nil
            waveActive = false
        }
    }

    private struct BreathSample {
        var amount: Double // 0 = exhaled, 1 = inhaled
        var label: String
        static let rest = BreathSample(amount: 0, label: "")
    }

    private func breathingState(at date: Date) -> BreathSample {
        guard breathingActive else { return .rest }
        let cycle = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10.0)
        if cycle < 4.0 {
            let p = cycle / 4.0
            let eased = 0.5 - 0.5 * cos(p * .pi)
            let left = max(1, Int(ceil(4.0 - cycle)))
            return BreathSample(amount: eased, label: "INHALE · \(left)S")
        } else {
            let p = (cycle - 4.0) / 6.0
            let eased = 0.5 + 0.5 * cos(p * .pi)
            let left = max(1, Int(ceil(10.0 - cycle)))
            return BreathSample(amount: eased, label: "EXHALE · \(left)S")
        }
    }

    @ViewBuilder
    private func wavedCard(progress: Double?, breath: BreathSample) -> some View {
        let shape = RoundedRectangle(cornerRadius: 38, style: .continuous)
        let elastic = progress.map { BreakWave.cardElastic(at: $0) } ?? BreakWave.CardElastic.identity

        card(progress: progress, breath: breath)
            .overlay {
                if let p = progress {
                    BreakWaveCardEffect(progress: p, kind: waveKind, shape: shape, lightMode: !t.dark)
                }
            }
            .scaleEffect(x: elastic.scaleX, y: elastic.scaleY, anchor: .bottom)
            .offset(y: elastic.offsetY)
    }

    private func card(progress: Double?, breath: BreathSample) -> some View {
        let pal = BreakWave.palette(for: waveKind)
        let awake = controlsAwake
        let breathScale: CGFloat = (breathingActive && !reduceMotion) ? CGFloat(0.93 + 0.11 * breath.amount) : 1.0
        return VStack(spacing: 18) {
            Pill(text: eyebrow, dot: glow, ghostSynced: true, revealed: awake)
                .swellTier(yPosition: 0.10, progress: progress, palette: pal, lightMode: !t.dark)

            Ticking(clock: model.clock) {
                ZStack {
                    if breathingActive && !t.highContrast {
                        let ringSize: CGFloat = 290 * breathScale
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        t.brkHi.opacity((t.dark ? 0.24 : 0.20) * (0.45 + 0.55 * breath.amount)),
                                        t.brk.opacity(0.05),
                                        .clear,
                                    ],
                                    center: .center,
                                    startRadius: 12,
                                    endRadius: ringSize * 0.56
                                )
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        t.brkMist.opacity((t.dark ? 0.42 : 0.52) * (0.35 + 0.65 * breath.amount)),
                                        lineWidth: 2
                                    )
                            )
                            .frame(width: ringSize, height: ringSize)
                            .allowsHitTesting(false)
                    }

                    TimerBlock(
                        fraction: dialFraction,
                        accent: glow,
                        seconds: dialSeconds,
                        clockSize: 96,
                        scale: 1.52,
                        subtitle: breathingActive ? breath.label : nil
                    )
                    .scaleEffect(breathingActive && !reduceMotion ? (0.97 + 0.045 * breath.amount) : 1.0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(breathingActive ? "\(HistoryMath.clock(dialSeconds)), \(breath.label)" : HistoryMath.clock(dialSeconds))
                }
                .frame(width: 312, height: 312)
            }
            .padding(.vertical, 4)
            .swellTier(yPosition: 0.48, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.85)

            controls
                .compositingGroup()
                .opacity(awake ? 1.0 : 0.16)
                .saturation(awake ? 1.0 : 0.35)
                .swellTier(yPosition: 0.84, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.72)

            Text("Esc to hide")
                .font(.system(size: 11))
                .tracking(0.25)
                .foregroundStyle(t.fg)
                .opacity(awake ? 0.48 : 0.18)
                .padding(.top, -6)
                .swellTier(yPosition: 0.94, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.55)
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 20)
        .frame(width: 430)
        .crystalGlassCard(glow: glow, radius: 38)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: awake)
        .onHover { hoveringCard = $0 }
    }

    private func currentProgress(at date: Date) -> Double? {
        guard waveActive, let start = waveStart, waveDuration > 0 else { return nil }
        let p = date.timeIntervalSince(start) / waveDuration
        guard p >= 0, p <= 1 else { return nil }
        return p
    }

    private func triggerWave(for next: AppModel.OverlayState) {
        guard next != .hidden else { return }
        triggerWave(kind: (next == .over) ? .breakFinish : .breakStart, duration: BreakWave.duration)
    }

    private func triggerWave(kind: BreakWaveKind, duration: TimeInterval) {
        guard !reduceMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        waveStopWork?.cancel()
        waveKind = kind
        waveDuration = duration
        waveStart = Date()
        waveActive = true
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { waveActive = false }
        }
        waveStopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1, execute: work)
    }

    private var eyebrow: String {
        switch state {
        case .waiting(let k), .running(let k): return "\(k.title) · \(model.roundText)"
        default:
            if let c = model.autoFocusCountdown { return "Focus starts in \(c)" }
            return "Focus · \(model.roundText)"
        }
    }

    private var dialFraction: Double {
        switch state {
        case .waiting: return 1
        case .running: return model.fractionLeft
        default: return 0
        }
    }

    private var dialSeconds: TimeInterval {
        switch state {
        case .over: return TimeInterval(model.settings.focusMinutes) * EkagraSettings.secondsPerMinute
        default: return model.remaining
        }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            switch state {
            case .waiting:
                Button("Start Break") { model.startBreak() }
                    .themedButton(.primary(t.brk), height: 42)
                    .keyboardShortcut(.defaultAction)
                Button(model.engine.canDelay ? "+5m" : "Max") { model.delay() }
                    .themedButton(.glass, height: 42, fill: false)
                    .disabled(!model.engine.canDelay)
                    .help(model.engine.canDelay
                        ? "Five more minutes of focus (\(TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak) left)"
                        : "You can delay a break twice in a row")
                Button("Skip") { model.skip() }
                    .themedButton(.glass, height: 42, fill: false)
                    .help("Skip this break")
            case .running:
                Button("End Early") { model.endBreakEarly() }
                    .themedButton(.glass, height: 42)
                Button("Hide") { model.hideOverlay() }
                    .themedButton(.primary(t.brk), height: 42)
                    .keyboardShortcut(.defaultAction)
            default:
                Button("Start Focus") { model.startFocus() }
                    .themedButton(.primary(t.focus), height: 42)
                    .keyboardShortcut(.defaultAction)
                if model.autoFocusCountdown != nil {
                    Button("Cancel") { model.cancelAutoFocus() }
                        .themedButton(.glass, height: 42)
                } else {
                    Button("Not Yet") { model.hideOverlay() }
                        .themedButton(.glass, height: 42)
                }
            }
        }
    }
}

// MARK: - Swell Wave Transition (elastic wave in Pastel Green / Pastel Tomato Red)

enum BreakWaveKind: Equatable {
    case breakStart
    case breakFinish
}

enum BreakWave {
    static let duration: TimeInterval = 1.75
    static let exitDuration: TimeInterval = 0.88
    static let panelDuration: TimeInterval = 0.90

    struct Palette {
        var primary: Color
        var secondary: Color
        var crest: Color
    }

    struct CardElastic {
        var scaleX: CGFloat
        var scaleY: CGFloat
        var offsetY: CGFloat
        static let identity = CardElastic(scaleX: 1, scaleY: 1, offsetY: 0)
    }

    static func palette(for kind: BreakWaveKind) -> Palette {
        switch kind {
        case .breakStart:
            // Pleasant pastel green cascade
            return Palette(primary: Color(hex: 0x4EB987), secondary: Color(hex: 0x82DBB2), crest: Color(hex: 0xB4EED3))
        case .breakFinish:
            // Pleasant pastel tomato red cascade
            return Palette(primary: Color(hex: 0xE87461), secondary: Color(hex: 0xF59E8E), crest: Color(hex: 0xFBBFB3))
        }
    }

    static func waveFrontY(at progress: Double) -> Double {
        let p = min(1, max(0, progress))
        let travel = min(1, p / 0.80)
        let eased = travel < 0.22
            ? 0.22 * pow(travel / 0.22, 1.55)
            : 0.22 + 0.78 * (1 - pow(1 - (travel - 0.22) / 0.78, 2.25))
        return 1.16 - eased * 1.44
    }

    static func cardElastic(at progress: Double) -> CardElastic {
        let p = min(1, max(0, progress))
        let squash = p < 0.16 ? sin((p / 0.16) * .pi) : 0
        let u = max(0, (p - 0.08) / 0.92)
        let envelope = exp(-4.2 * u) * sin(min(1, u / 0.14) * .pi * 0.5)
        let harmonic = sin(u * .pi * 2.65) * envelope

        let scaleY = 1.0 - 0.024 * squash + 0.036 * harmonic
        let scaleX = 1.0 + 0.018 * squash - 0.016 * harmonic
        let offsetY = 4.5 * squash - 9.0 * harmonic
        return CardElastic(scaleX: CGFloat(scaleX), scaleY: CGFloat(scaleY), offsetY: CGFloat(offsetY))
    }
}

struct SwellTierModifier: ViewModifier {
    var yPosition: Double
    var progress: Double?
    var palette: BreakWave.Palette
    var lightMode: Bool
    var stretchWeight: Double = 1.0

    @ViewBuilder func body(content: Content) -> some View {
        if let p = progress {
            let fade = sin(min(1, max(0, p) / 0.92) * .pi)
            let frontY = BreakWave.waveFrontY(at: p)
            let delta = yPosition - frontY
            let crest = exp(-pow(delta / 0.18, 2)) * fade
            let wake = delta > 0 ? exp(-delta * 4.4) * sin(delta * 13.0) * fade : 0

            let w = stretchWeight
            let sx = 1.0 + (0.045 * crest - 0.016 * wake) * w
            let sy = 1.0 + (0.082 * crest - 0.026 * wake) * w
            let dy = (-13.0 * crest + 6.5 * wake) * w
            let blurRadius = 6.2 * crest * w
            let chromaShift = 6.0 * crest * w
            let chromaAlpha = (lightMode ? 0.22 : 0.36) * crest * w

            ZStack {
                if chromaAlpha > 0.015 {
                    content
                        .colorMultiply(palette.primary)
                        .offset(y: -chromaShift)
                        .blur(radius: blurRadius * 0.9)
                        .opacity(chromaAlpha)
                        .blendMode(lightMode ? .normal : .plusLighter)
                        .allowsHitTesting(false)
                    content
                        .colorMultiply(palette.crest)
                        .offset(y: chromaShift * 0.85)
                        .blur(radius: blurRadius * 0.9)
                        .opacity(chromaAlpha * 0.85)
                        .blendMode(lightMode ? .normal : .plusLighter)
                        .allowsHitTesting(false)
                }
                content
                    .blur(radius: blurRadius)
            }
            .scaleEffect(x: CGFloat(sx), y: CGFloat(sy), anchor: .center)
            .offset(y: CGFloat(dy))
        } else {
            content
        }
    }
}

extension View {
    func swellTier(yPosition: Double, progress: Double?, palette: BreakWave.Palette,
                   lightMode: Bool, stretchWeight: Double = 1.0) -> some View {
        modifier(SwellTierModifier(yPosition: yPosition, progress: progress,
                                   palette: palette, lightMode: lightMode, stretchWeight: stretchWeight))
    }
}

struct BreakWaveCardEffect: View {
    var progress: Double
    var kind: BreakWaveKind
    var shape: RoundedRectangle
    var lightMode: Bool

    var body: some View {
        let p = min(1, max(0, progress))
        let frontY = BreakWave.waveFrontY(at: p)
        let travel = min(1, max(0, (1.16 - frontY) / 1.44))
        let sweep = sin(min(1, p / 0.86) * .pi)
        let borderHalo = p > 0.30 ? sin(min(1, (p - 0.30) / 0.70) * .pi) : 0
        let pal = BreakWave.palette(for: kind)

        GeometryReader { geo in
            let size = geo.size
            let origin = CGPoint(x: size.width * 0.5, y: size.height * 0.92)
            let maxR = hypot(size.width * 0.56, size.height * 0.96) * 1.12
            let radius = max(14, maxR * travel)
            let trailingRadius = max(8, radius - 42)

            ZStack {
                if sweep > 0.01 {
                    Canvas { ctx, _ in
                        func circle(_ r: CGFloat) -> Path {
                            Path(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2))
                        }

                        ctx.drawLayer { l in
                            l.addFilter(.blur(radius: 22))
                            l.stroke(circle(radius), with: .color(pal.primary.opacity((lightMode ? 0.30 : 0.44) * sweep)), lineWidth: 38)
                            l.stroke(circle(max(6, radius - 14)), with: .color(pal.crest.opacity((lightMode ? 0.22 : 0.34) * sweep)), lineWidth: 20)
                            l.stroke(circle(radius + 12), with: .color(pal.secondary.opacity((lightMode ? 0.18 : 0.28) * sweep)), lineWidth: 16)
                        }

                        ctx.stroke(circle(max(4, radius - 7)), with: .color(pal.crest.opacity(0.46 * sweep)), lineWidth: 3.5)
                        ctx.stroke(circle(radius), with: .color(pal.primary.opacity(0.76 * sweep)), lineWidth: 2.6)
                        ctx.stroke(circle(radius + 7), with: .color(pal.secondary.opacity(0.48 * sweep)), lineWidth: 3.5)

                        if radius > 56 {
                            ctx.stroke(circle(trailingRadius), with: .color(pal.secondary.opacity(0.22 * sweep)), lineWidth: 1.6)
                        }

                        ctx.stroke(circle(radius), with: .color(.white.opacity((lightMode ? 0.54 : 0.78) * sweep)), lineWidth: 1.8)
                    }
                    .blendMode(lightMode ? .normal : .plusLighter)
                }

                if borderHalo > 0.01 {
                    let haloGradient = LinearGradient(
                        colors: [
                            pal.primary.opacity(0.88),
                            pal.secondary.opacity(0.65),
                            pal.crest.opacity(0.32),
                            .clear,
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    shape.strokeBorder(haloGradient, lineWidth: 3.2)
                        .blur(radius: 7)
                        .opacity(0.88 * borderHalo)
                    shape.strokeBorder(haloGradient, lineWidth: 1.4)
                        .opacity(0.92 * borderHalo)
                }
            }
            .clipShape(shape)
        }
        .allowsHitTesting(false)
    }
}

private struct BreakBackdropPulse: View {
    var progress: Double
    var kind: BreakWaveKind
    var accent: Color

    var body: some View {
        let p = min(1, max(0, progress))
        let eased = 1 - pow(1 - p, 2.2)
        let alpha = sin(p * .pi)
        let pal = BreakWave.palette(for: kind)

        GeometryReader { geo in
            if alpha > 0.01 {
                let size = geo.size
                let maxR = hypot(size.width * 0.5, size.height * 0.5) * 1.12
                let r = max(40, maxR * eased)
                let spread: CGFloat = 140
                let inner = max(0, r - spread)
                let outer = r + spread
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: accent.opacity(0.14 * alpha), location: 0.34),
                        .init(color: pal.primary.opacity(0.24 * alpha), location: 0.50),
                        .init(color: pal.secondary.opacity(0.12 * alpha), location: 0.68),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: UnitPoint(x: 0.5, y: 0.56),
                    startRadius: inner,
                    endRadius: outer
                )
            }
        }
    }
}
