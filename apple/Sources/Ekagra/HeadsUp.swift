import AppKit
import EkagraCore
import SwiftUI

/// The small glass card 10 seconds before a break. It closes itself after about 3 seconds unless hovered.
@MainActor
final class HeadsUpController {
    private let model: AppModel
    private let state = HeadsUpState()
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var remainingVisible: TimeInterval = visibleSeconds
    private var countdownStartedAt: Date?
    static let visibleSeconds: TimeInterval = 3

    init(model: AppModel) {
        self.model = model
        state.onHoverChange = { [weak self] hovering in self?.setHovered(hovering) }
    }

    func show() {
        let p = panel ?? makePanel()
        panel = p
        guard let screen = NSScreen.main else { return }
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

        remainingVisible = Self.visibleSeconds
        state.isHovered = false
        state.resumeDuration = Self.visibleSeconds
        state.pausedFraction = 1
        state.generation += 1
        scheduleAutoHide(after: remainingVisible)
        NotificationCenter.default.post(name: .focusHeadsUpShown, object: nil)
    }

    func hide() {
        hideWork?.cancel()
        hideWork = nil
        countdownStartedAt = nil
        state.isHovered = false
        guard let p = panel else { return }
        let fadeOut: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.05 : 0.3
        NSAnimationContext.runAnimationGroup({ $0.duration = fadeOut; p.animator().alphaValue = 0 }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard p.alphaValue == 0 else { return }   // shown again while fading out
                p.orderOut(nil)
                // drop the card: a hidden one would keep following the clock
                if self?.panel === p { self?.panel = nil }
            }
        })
    }

    private func setHovered(_ hovering: Bool) {
        guard panel != nil, hovering != state.isHovered else { return }
        if hovering {
            hideWork?.cancel()
            hideWork = nil
            if let started = countdownStartedAt {
                remainingVisible = max(0.35, remainingVisible - Date().timeIntervalSince(started))
            }
            countdownStartedAt = nil
            state.pausedFraction = CGFloat(min(1, max(0, remainingVisible / Self.visibleSeconds)))
            state.isHovered = true
        } else {
            state.resumeDuration = remainingVisible
            state.isHovered = false
            scheduleAutoHide(after: remainingVisible)
        }
    }

    private func scheduleAutoHide(after seconds: TimeInterval) {
        hideWork?.cancel()
        countdownStartedAt = Date()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    private func makePanel() -> NSPanel {
        let view = HeadsUpView(model: model, state: state, dismiss: { [weak self] in self?.hide() })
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

@MainActor
final class HeadsUpState: ObservableObject {
    @Published var isHovered = false
    @Published var pausedFraction: CGFloat = 1
    @Published var resumeDuration: TimeInterval = HeadsUpController.visibleSeconds
    @Published var generation = 0
    var onHoverChange: ((Bool) -> Void)?
}

extension Notification.Name {
    static let focusHeadsUpShown = Notification.Name("focusHeadsUpShown")
}

struct HeadsUpView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var state: HeadsUpState
    var dismiss: () -> Void
    /// The card counts down the seconds, and it exists only while it is up.
    @ObservedObject private var clock: AppModel.Clock

    init(model: AppModel, state: HeadsUpState, dismiss: @escaping () -> Void) {
        self.model = model
        self.state = state
        self.dismiss = dismiss
        _clock = ObservedObject(wrappedValue: model.clock)
    }
    @State private var closing: CGFloat = 1
    @Environment(\.theme) private var t

    private var secondsLeft: Int { max(0, Int(model.remaining.rounded(.up))) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                (Text("0") + Text(String(format: ":%02d", min(99, secondsLeft))).foregroundColor(t.dim))
                    .font(t.num(40)).tracking(-1.5).monospacedDigit().foregroundStyle(t.fg).themeNumerals(t.focus)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Break in \(secondsLeft) second\(secondsLeft == 1 ? "" : "s")").font(.system(size: 15, weight: .medium)).foregroundStyle(t.fg)
                    Text(model.label.isEmpty ? "Wrapping up focus" : "Wrapping up “\(model.label)”")
                        .font(.system(size: 13)).foregroundStyle(t.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            DotCount(total: 10, lit: min(10, secondsLeft), color: t.focus).padding(.horizontal, 4)
            HStack(spacing: 8) {
                if model.engine.canDelay {
                    Button { model.delay(); dismiss() } label: { Text("+5 min") }
                        .themedButton(.primary(t.focus), height: 34)
                }
                Button { model.skipNextBreak = true; dismiss() } label: {
                    Text(model.skipNextBreak ? "Break Will Be Skipped" : "Skip Break")
                }
                .themedButton(.glass, height: 34)
                .disabled(model.skipNextBreak)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(t.track)
                    Capsule()
                        .fill(t.fg.opacity(state.isHovered ? 0.78 : 0.55))
                        .frame(width: g.size.width * closing)
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(width: 380)
        .themeCard(glow: t.focus, radius: 30, glowY: 0.62)
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onHover { state.onHoverChange?($0) }
        .padding(34)
        .onChange(of: state.generation) { _, _ in
            closing = 1
            withAnimation(.linear(duration: HeadsUpController.visibleSeconds)) { closing = 0 }
        }
        .onChange(of: state.isHovered) { _, hovering in
            if hovering {
                withAnimation(.linear(duration: 0)) { closing = state.pausedFraction }
            } else {
                withAnimation(.linear(duration: state.resumeDuration)) { closing = 0 }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusHeadsUpShown)) { _ in
            guard !state.isHovered else { return }
            closing = 1
            withAnimation(.linear(duration: HeadsUpController.visibleSeconds)) { closing = 0 }
        }
    }
}
