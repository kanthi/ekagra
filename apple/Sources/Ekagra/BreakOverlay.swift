import AppKit
import Combine
import EkagraCore
import SwiftUI

/// The full-screen break: a blurred glass layer on every display. Esc hides it; the break keeps running.
@MainActor
final class BreakOverlayController {
    private let model: AppModel
    private var windows: [OverlayWindow] = []
    private var bag = Set<AnyCancellable>()

    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        LookStore.shared.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async { self?.updateAppearances() }
            }
            .store(in: &bag)
    }

    private func updateAppearances() {
        let a = NSAppearance(named: LookStore.shared.isDark ? .darkAqua : .aqua)
        for w in windows { w.blurView.appearance = a }
    }

    func sync() {
        if model.overlayVisible {
            if windows.isEmpty { rebuild() }
        } else {
            tearDown()
        }
    }

    private func rebuild() {
        tearDown()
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

    private func tearDown() {
        let old = windows
        windows = []
        let fadeOut: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.25
        for w in old {
            NSAnimationContext.runAnimationGroup({ $0.duration = fadeOut; w.animator().alphaValue = 0 }, completionHandler: {
                // close, not just hide: a closed window is freed, so its view stops following the clock
                MainActor.assumeIsolated { w.close() }
            })
        }
    }
}

final class OverlayWindow: NSWindow {
    var onEscape: (() -> Void)?
    let blurView: NSVisualEffectView

    @MainActor
    init(screen: NSScreen, primary: Bool, model: AppModel) {
        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: screen.frame.size))
        self.blurView = blur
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
        let host = NSHostingView(rootView: ThemeRoot { BreakView(model: model, showControls: primary) })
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
    @Environment(\.theme) private var t

    @State private var waveStart: Date?
    @State private var waveKind: BreakWaveKind = .breakStart
    @State private var waveActive = false
    @State private var lastState: AppModel.OverlayState?
    @State private var waveStopWork: DispatchWorkItem?
    @State private var guidanceIndex = 0

    private static let breakPrompts = [
        "Look away from the screen and let your eyes rest.",
        "Drop your shoulders and take a slow, steady breath.",
        "Stand up, stretch, or grab a glass of water.",
        "Unclench your jaw and soften your gaze for a moment.",
        "Step back from your desk and let your mind wander.",
    ]

    private var state: AppModel.OverlayState { model.overlayState }
    private var glow: Color { state == .over ? t.focus : t.brk }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !waveActive)) { timeline in
            let waveProgress = currentProgress(at: timeline.date)
            ZStack {
                // The window behind is the blurred desktop; the theme tints it so the card stands out.
                t.veil.ignoresSafeArea()
                if let p = waveProgress {
                    BreakBackdropPulse(progress: p, kind: waveKind, accent: glow)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                if showControls {
                    wavedCard(progress: waveProgress)
                } else {
                    // Other displays get the backdrop, the wave pulse, and the time.
                    Ticking(clock: model.clock) {
                        ClockText(seconds: dialSeconds, size: 92, accent: glow)
                    }
                    .blur(radius: waveProgress.map { 6 * sin(min(1, $0 / 0.8) * .pi) } ?? 0)
                }
            }
        }
        .onAppear {
            lastState = state
            guidanceIndex = abs(model.roundsDone) % Self.breakPrompts.count
            triggerWave(for: state)
        }
        .onChange(of: state) { _, next in
            guard next != lastState else { return }
            if case .waiting = next {
                guidanceIndex = (guidanceIndex + 1) % Self.breakPrompts.count
            } else if case .running = next, case .waiting = lastState {
                // Keep the same prompt from waiting into running for this break.
            } else if case .running = next {
                guidanceIndex = (guidanceIndex + 1) % Self.breakPrompts.count
            }
            lastState = next
            if next != .hidden { triggerWave(for: next) }
        }
    }

    @ViewBuilder
    private func wavedCard(progress: Double?) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(38, t.radius), style: .continuous)
        let elastic = progress.map { BreakWave.cardElastic(at: $0) } ?? BreakWave.CardElastic.identity

        card(progress: progress)
            .overlay {
                if let p = progress {
                    BreakWaveCardEffect(progress: p, kind: waveKind, shape: shape, lightMode: !t.dark)
                }
            }
            .scaleEffect(x: elastic.scaleX, y: elastic.scaleY, anchor: .bottom)
            .offset(y: elastic.offsetY)
    }

    private func card(progress: Double?) -> some View {
        let pal = BreakWave.palette(for: waveKind)
        return VStack(spacing: 18) {
            Pill(text: eyebrow, dot: glow)
                .swellTier(yPosition: 0.08, progress: progress, palette: pal, lightMode: !t.dark)

            VStack(spacing: 6) {
                Text(heading)
                    .font(.system(size: 30, weight: .medium))
                    .tracking(-0.5)
                    .foregroundStyle(t.fg)
                    .contentTransition(.opacity)
                if let guidance {
                    Text(guidance)
                        .font(.system(size: 14))
                        .foregroundStyle(t.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .swellTier(yPosition: 0.22, progress: progress, palette: pal, lightMode: !t.dark)

            Ticking(clock: model.clock) {
                TimerBlock(fraction: dialFraction, accent: glow, seconds: dialSeconds, clockSize: 92, scale: 1.15)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(HistoryMath.clock(dialSeconds))
            }
            .swellTier(yPosition: 0.52, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.85)

            controls
                .swellTier(yPosition: 0.80, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.72)

            Text(hint)
                .font(.system(size: 12))
                .foregroundStyle(t.muted)
                .swellTier(yPosition: 0.93, progress: progress, palette: pal, lightMode: !t.dark, stretchWeight: 0.6)
        }
        .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 22)
        .frame(width: 500)
        .themeCard(glow: glow)
    }

    private func currentProgress(at date: Date) -> Double? {
        guard waveActive, let start = waveStart else { return nil }
        let p = date.timeIntervalSince(start) / BreakWave.duration
        guard p >= 0, p <= 1 else { return nil }
        return p
    }

    private func triggerWave(for next: AppModel.OverlayState) {
        guard next != .hidden else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        waveStopWork?.cancel()
        waveKind = (next == .over) ? .breakFinish : .breakStart
        waveStart = Date()
        waveActive = true
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { waveActive = false }
        }
        waveStopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + BreakWave.duration + 0.1, execute: work)
    }

    private var eyebrow: String {
        switch state {
        case .waiting(let k), .running(let k): return "\(k.title) · round \(model.roundText)"
        default: return "Next: focus · round \(model.roundText)"
        }
    }

    private var heading: String {
        switch state {
        case .waiting: return "Time for a break"
        case .running: return "On a break"
        default:
            if let c = model.autoFocusCountdown { return "Focus starts in \(c)" }
            return "Break's over"
        }
    }

    private var guidance: String? {
        switch state {
        case .waiting, .running:
            return Self.breakPrompts[guidanceIndex % Self.breakPrompts.count]
        case .over:
            return model.autoFocusCountdown == nil ? "Ready whenever you want to begin your next stretch." : nil
        case .hidden:
            return nil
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

    private var hint: String {
        switch state {
        case .running: return "Esc hides this screen. The break keeps running in the menu bar."
        case .waiting: return "Esc hides this screen. The break waits in the menu bar."
        default: return "Esc hides this screen."
        }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            switch state {
            case .waiting:
                Button("Start Break") { model.startBreak() }
                    .themedButton(.chargeKey(t.brk))
                    .keyboardShortcut(.defaultAction)
                Button(model.engine.canDelay ? "+5 min" : "No More Delays") { model.delay() }
                    .themedButton(.glass)
                    .disabled(!model.engine.canDelay)
                    .help(model.engine.canDelay ? "Five more minutes of focus, then this break" : "You can delay a break twice in a row")
                Button("Skip Break") { model.skip() }.themedButton(.glass)
            case .running:
                Button("End Break Early") { model.endBreakEarly() }.themedButton(.glass)
                Button("Hide") { model.hideOverlay() }
                    .themedButton(.chargeKey(t.brk))
                    .keyboardShortcut(.defaultAction)
            default:
                Button("Start Focus") { model.startFocus() }
                    .themedButton(.chargeKey(t.focus))
                    .keyboardShortcut(.defaultAction)
                if model.autoFocusCountdown != nil {
                    Button("Cancel") { model.cancelAutoFocus() }.themedButton(.glass)
                } else {
                    Button("Not Yet") { model.hideOverlay() }.themedButton(.glass)
                }
            }
        }
    }
}

private enum BreakWaveKind {
    case breakStart
    case breakFinish
}

private enum BreakWave {
    /// Lush, slower 1.75 s Swell duration matching the PeekDesign / Jakub Antalik elastic transition.
    static let duration: TimeInterval = 1.75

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
            return Palette(primary: Color(hex: 0x2AE89E), secondary: Color(hex: 0x45D9FF), crest: Color(hex: 0x8F7EFF))
        case .breakFinish:
            return Palette(primary: Color(hex: 0xFFB045), secondary: Color(hex: 0xFF6A4A), crest: Color(hex: 0xF25BA2))
        }
    }

    /// Normalized vertical wave position sweeping smoothly from below the bottom button (1.16)
    /// past the top edge (-0.28) over the first 80% of the transition.
    static func waveFrontY(at progress: Double) -> Double {
        let p = min(1, max(0, progress))
        let travel = min(1, p / 0.80)
        let eased = travel < 0.22
            ? 0.22 * pow(travel / 0.22, 1.55)
            : 0.22 + 0.78 * (1 - pow(1 - (travel - 0.22) / 0.78, 2.25))
        return 1.16 - eased * 1.44
    }

    /// Whole-card elastic rubbery physics: brief bottom anticipation squash -> upward swell stretch
    /// -> damped harmonic spring settle back to rest.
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

/// Applies traveling wave elasticity to each vertical tier inside the break card:
/// as the curved wavefront passes through a row, it swells outward, lifts upward, softens into
/// chromatic optical blur on the crest, and springs elastically back into razor-sharp focus.
private struct SwellTierModifier: ViewModifier {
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
            let chromaAlpha = (lightMode ? 0.24 : 0.38) * crest * w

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

private extension View {
    func swellTier(yPosition: Double, progress: Double?, palette: BreakWave.Palette,
                   lightMode: Bool, stretchWeight: Double = 1.0) -> some View {
        modifier(SwellTierModifier(yPosition: yPosition, progress: progress,
                                   palette: palette, lightMode: lightMode, stretchWeight: stretchWeight))
    }
}

/// Chromatic radial swell rings and lingering upper-edge halo sweeping across the break card.
private struct BreakWaveCardEffect: View {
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

                        // Wide liquid dispersion bloom riding the swell
                        ctx.drawLayer { l in
                            l.addFilter(.blur(radius: 22))
                            l.stroke(circle(radius), with: .color(pal.primary.opacity((lightMode ? 0.32 : 0.46) * sweep)), lineWidth: 38)
                            l.stroke(circle(max(6, radius - 14)), with: .color(pal.crest.opacity((lightMode ? 0.22 : 0.34) * sweep)), lineWidth: 20)
                            l.stroke(circle(radius + 12), with: .color(pal.secondary.opacity((lightMode ? 0.18 : 0.28) * sweep)), lineWidth: 16)
                        }

                        // Primary chromatic dispersion split rings
                        ctx.stroke(circle(max(4, radius - 7)), with: .color(pal.crest.opacity(0.46 * sweep)), lineWidth: 3.5)
                        ctx.stroke(circle(radius), with: .color(pal.primary.opacity(0.76 * sweep)), lineWidth: 2.6)
                        ctx.stroke(circle(radius + 7), with: .color(pal.secondary.opacity(0.48 * sweep)), lineWidth: 3.5)

                        // Subtle elastic echo ripple trailing behind the main crest
                        if radius > 56 {
                            ctx.stroke(circle(trailingRadius), with: .color(pal.secondary.opacity(0.22 * sweep)), lineWidth: 1.6)
                        }

                        // Crisp specular liquid wavefront crest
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

/// Subtle expanding atmospheric ring across the blurred desktop behind the break card.
private struct BreakBackdropPulse: View {
    var progress: Double
    var kind: BreakWaveKind
    var accent: Color

    var body: some View {
        let p = min(1, max(0, progress))
        let eased = 1 - pow(1 - p, 2.2)
        let alpha = sin(p * .pi)
        let pal = BreakWave.palette(for: kind)

        Canvas { ctx, size in
            guard alpha > 0.01 else { return }
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.56)
            let maxR = hypot(size.width * 0.5, size.height * 0.5) * 1.12
            let r = max(40, maxR * eased)
            let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 48))
                l.stroke(ring, with: .color(pal.primary.opacity(0.24 * alpha)), lineWidth: 100)
                l.stroke(ring, with: .color(accent.opacity(0.16 * alpha)), lineWidth: 48)
            }
        }
    }
}
