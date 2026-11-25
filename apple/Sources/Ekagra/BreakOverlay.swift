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
        let fadeIn: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.35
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

    private var state: AppModel.OverlayState { model.overlayState }
    private var glow: Color { state == .over ? t.focus : t.brk }

    var body: some View {
        ZStack {
            // The window behind is the blurred desktop; the theme tints it so the card stands out.
            t.veil.ignoresSafeArea()
            if showControls {
                card
            } else {
                // Other displays get the backdrop and the time only.
                Ticking(clock: model.clock) {
                    ClockText(seconds: dialSeconds, size: 92, accent: glow)
                }
            }
        }
    }

    private var card: some View {
        VStack(spacing: 16) {
            Pill(text: eyebrow, dot: glow)
            Text(heading).font(.system(size: 30, weight: .medium)).tracking(-0.5).foregroundStyle(t.fg)
            Ticking(clock: model.clock) {
                TimerBlock(fraction: dialFraction, accent: glow, seconds: dialSeconds, clockSize: 92, scale: 1.15)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(HistoryMath.clock(dialSeconds))
            }
            HStack(spacing: 6) {
                FrostTile(cool: state != .over) { leftTile }
                FrostTile(flip: true, cool: state != .over) { rightTile }
            }
            controls
            Text(hint).font(.system(size: 12)).foregroundStyle(t.muted)
        }
        .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 18)
        .frame(width: 520)
        .themeCard(glow: glow)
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

    @ViewBuilder private var leftTile: some View {
        switch state {
        case .waiting:
            TileText(key: "You focused", value: Num.value("\(model.settings.focusMinutes)", unit: " min", dim: t.dim),
                     note: model.label.isEmpty ? "this round" : "on “\(model.label)”")
        case .running:
            let endsAt: Date = {
                if case .running(let end) = model.engine.phase { return end }
                return Date(timeIntervalSinceNow: model.remaining)
            }()
            TileText(key: "Ends at", value: Text(endsAt, format: .dateTime.hour().minute()),
                     note: "look away from the screen")
        default:
            TileText(key: "Today", value: Num.duration(minutes: model.today.minutes, dim: t.dim), note: "\(model.today.focusCount) focus")
        }
    }

    @ViewBuilder private var rightTile: some View {
        switch state {
        case .waiting:
            let left = TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak
            TileText(key: "Delays left", value: Num.value("\(left)", unit: " of \(TimerEngine.maxDelaysPerBreak)", dim: t.dim), note: "+5 min each")
        case .running:
            TileText(key: "Then", value: Num.value("\(model.settings.focusMinutes)", unit: " min", dim: t.dim), note: "focus")
        default:
            TileText(key: "Next", value: Num.value("\(model.settings.focusMinutes)", unit: " min", dim: t.dim), note: "focus, round \(model.engine.round)")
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
                    .themedButton(.primary(t.brk))
                    .keyboardShortcut(.defaultAction)
                Button(model.engine.canDelay ? "+5 min" : "No More Delays") { model.delay() }
                    .themedButton(.glass)
                    .disabled(!model.engine.canDelay)
                    .help(model.engine.canDelay ? "Five more minutes of focus, then this break" : "You can delay a break twice in a row")
                Button("Skip Break") { model.skip() }.themedButton(.glass)
            case .running:
                Button("End Break Early") { model.endBreakEarly() }.themedButton(.glass)
                Button("Hide") { model.hideOverlay() }.themedButton(.glass)
            default:
                Button("Start Focus") { model.startFocus() }
                    .themedButton(.primary(t.focus))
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
