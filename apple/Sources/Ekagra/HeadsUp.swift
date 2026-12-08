import AppKit
import Combine
import EkagraCore
import SwiftUI

/// The small Prism Bento glass card 10 seconds before a break. Stays open until the last 2 seconds remain.
@MainActor
final class HeadsUpController {
    private let model: AppModel
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var clockBag: AnyCancellable?
    private var liveClockActive = false
    static let defaultVisibleSeconds: TimeInterval = 8
    static let autoDismissRemainingSeconds: TimeInterval = 2

    init(model: AppModel) { self.model = model }

    func show() {
        let p = panel ?? makePanel()
        panel = p
        guard let screen = NSScreen.main else { return }
        if !liveClockActive {
            liveClockActive = true
            model.beginLiveClock()
        }
        p.contentView?.layoutSubtreeIfNeeded()
        var size = p.contentView?.fittingSize ?? .zero
        if size.width < 50 || size.height < 30 { size = NSSize(width: 448, height: 210) }
        let vf = screen.visibleFrame
        p.setFrame(NSRect(x: vf.maxX - size.width + 26, y: vf.maxY - size.height + 30, width: size.width, height: size.height), display: true)
        p.contentView?.frame = NSRect(origin: .zero, size: size)
        p.contentView?.needsLayout = true
        p.contentView?.layoutSubtreeIfNeeded()
        p.display()
        p.alphaValue = 0
        p.orderFrontRegardless()
        let fadeIn: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.25
        NSAnimationContext.runAnimationGroup { $0.duration = fadeIn; p.animator().alphaValue = 1 }

        let rem = model.engine.remaining(at: Date())
        let enforceCutoff = model.engine.isRunning && model.engine.kind == .focus && rem <= TimerEngine.headsUpSeconds + 2
        let staySeconds = enforceCutoff
            ? max(0.25, rem - Self.autoDismissRemainingSeconds)
            : Self.defaultVisibleSeconds

        NotificationCenter.default.post(
            name: .focusHeadsUpShown,
            object: nil,
            userInfo: ["duration": staySeconds]
        )

        clockBag = nil
        if enforceCutoff {
            clockBag = model.clock.$now.sink { [weak self] now in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let engine = self.model.engine
                    if !engine.isRunning || engine.kind != .focus
                        || engine.remaining(at: now) <= Self.autoDismissRemainingSeconds {
                        self.hide()
                    }
                }
            }
        }

        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + staySeconds + 0.05, execute: w)
    }

    func hide() {
        hideWork?.cancel()
        hideWork = nil
        clockBag = nil
        if liveClockActive {
            liveClockActive = false
            model.endLiveClock()
        }
        guard let p = panel else { return }
        let fadeOut: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.3
        NSAnimationContext.runAnimationGroup({ $0.duration = fadeOut; p.animator().alphaValue = 0 }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard p.alphaValue == 0 else { return }
                p.orderOut(nil)
                if self?.panel === p { self?.panel = nil }
            }
        })
    }

    private func makePanel() -> NSPanel {
        let view = HeadsUpView(model: model, dismiss: { [weak self] in self?.hide() })
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.hidesOnDeactivate = false
        let host = NSHostingView(rootView: ThemeRoot { view })
        host.sizingOptions = [.intrinsicContentSize]
        p.contentView = host
        return p
    }
}

extension Notification.Name {
    static let focusHeadsUpShown = Notification.Name("focusHeadsUpShown")
}

struct HeadsUpView: View {
    @ObservedObject var model: AppModel
    var dismiss: () -> Void
    @ObservedObject private var clock: AppModel.Clock

    init(model: AppModel, dismiss: @escaping () -> Void) {
        self.model = model
        self.dismiss = dismiss
        _clock = ObservedObject(wrappedValue: model.clock)
    }
    @State private var closing: CGFloat = 1
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var secondsLeft: Int { max(0, Int(model.remaining.rounded(.up))) }
    private var fraction: Double { min(1, max(0, Double(secondsLeft) / 10.0)) }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                // Compact Halo Circle enclosing 0:08 countdown
                ZStack {
                    HaloCircle(fraction: fraction, accent: t.focus, compact: true, dark: t.dark, highContrast: t.highContrast)
                        .equatable()
                        .frame(width: 58, height: 58)
                    (Text("0") + Text(String(format: ":%02d", min(99, secondsLeft))).foregroundColor(t.dim))
                        .font(t.num(12.5))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: 36)
                        .foregroundStyle(t.fg)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(secondsLeft) seconds left")

                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in \(secondsLeft) second\(secondsLeft == 1 ? "" : "s")")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(t.fg)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text("Wrapping up focus")
                        .font(.system(size: 12.5))
                        .foregroundStyle(t.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)

                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .themedButton(.glass, height: 26, fill: false, iconOnly: true)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
            }

            HStack(spacing: 8) {
                if model.engine.canDelay {
                    Button { model.delay(); dismiss() } label: { Text("+5 min") }
                        .themedButton(.primary(t.focus), height: 34)
                }
                Button { model.skipNextBreak = true; dismiss() } label: {
                    Text(model.skipNextBreak ? "Break Skipped" : "Skip Break")
                }
                .themedButton(.glass, height: 34)
                .disabled(model.skipNextBreak)
            }

            // Auto-dismiss hairline in pastel tomato red
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(t.track)
                    Capsule()
                        .fill(LinearGradient(colors: [t.focus, t.focusHi], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * closing)
                        .shadow(color: t.glow > 0 ? t.focus.opacity(0.6) : .clear, radius: 4)
                }
            }
            .frame(height: 2.5)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(width: 372)
        .themeCard(glow: t.focus, radius: 28, glowY: 0.55)
        .padding(34)
        .onReceive(NotificationCenter.default.publisher(for: .focusHeadsUpShown)) { n in
            let dur = (n.userInfo?["duration"] as? TimeInterval) ?? HeadsUpController.defaultVisibleSeconds
            if reduceMotion {
                closing = 1
            } else {
                closing = 1
                withAnimation(.linear(duration: max(0.1, dur))) { closing = 0 }
            }
        }
    }
}
