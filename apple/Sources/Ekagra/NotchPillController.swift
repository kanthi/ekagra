import AppKit
import Combine
import EkagraCore
import SwiftUI

/// Dynamic Notch Pill hugging the MacBook Pro/Air camera cutout (or top-center on external displays).
/// Flush with the physical notch height at rest; clicks to expand quick controls cleanly below the cutout.
@MainActor
final class NotchPillController {
    private let model: AppModel
    private var panel: NotchOverlayPanel?
    private var clickMonitor: Any?
    private var bag = Set<AnyCancellable>()
    private var liveClockActive = false
    private var isExpanded = false
    private var currentScreen: NSScreen?

    // Shadow apron for the expanded drawer (zero top inset so the pill stays flush with the screen top).
    private static let shadowPadX: CGFloat = 18
    private static let shadowPadBottom: CGFloat = 20

    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuildIfNeeded() }
            .store(in: &bag)
    }

    func sync() {
        let shouldShow = model.settings.notchPillEnabled && !model.overlayVisible
        if shouldShow {
            if panel == nil {
                createAndShow()
            } else {
                updateFrame(animated: false)
            }
        } else if panel != nil {
            tearDown()
        }
    }

    private func rebuildIfNeeded() {
        guard panel != nil else { return }
        isExpanded = false
        tearDown()
        if model.settings.notchPillEnabled && !model.overlayVisible {
            createAndShow()
        }
    }

    private func targetScreen() -> NSScreen? {
        if let notched = NSScreen.screens.first(where: { Self.notchWidth(on: $0) > 0 }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private static func notchWidth(on screen: NSScreen) -> CGFloat {
        guard screen.safeAreaInsets.top > 0,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            return 0
        }
        let gap = right.minX - left.maxX
        return gap > 40 ? gap : 0
    }

    private struct Metrics {
        var notchW: CGFloat
        var barH: CGFloat
        var collapsedW: CGFloat
        var expandedW: CGFloat
        var expandedH: CGFloat
    }

    private func metrics(for screen: NSScreen) -> Metrics {
        let hwNotch = Self.notchWidth(on: screen)
        // Exact hardware notch height so nothing hangs below the bezel when collapsed.
        let barH: CGFloat = hwNotch > 0 ? screen.safeAreaInsets.top : 28
        // Symmetric ultra-slim ears (52 pt each) wrapping tight around the physical camera notch.
        let collapsedW: CGFloat = hwNotch > 0 ? (hwNotch + 104) : 138
        let expandedW: CGFloat = max(296, hwNotch > 0 ? (hwNotch + 128) : 296)
        let expandedH: CGFloat = barH + 54
        return Metrics(notchW: hwNotch, barH: barH, collapsedW: collapsedW, expandedW: expandedW, expandedH: expandedH)
    }

    private func createAndShow() {
        guard let screen = targetScreen() else { return }
        currentScreen = screen
        let m = metrics(for: screen)

        let view = makeView(metrics: m)
        let p = NotchOverlayPanel(content: view)
        panel = p
        if !liveClockActive {
            liveClockActive = true
            model.beginLiveClock()
        }
        updateFrame(animated: false)
        p.orderFrontRegardless()
    }

    private func makeView(metrics m: Metrics) -> NotchPillView {
        NotchPillView(
            model: model,
            hardwareNotchWidth: m.notchW,
            barHeight: m.barH,
            expanded: isExpanded,
            shadowPadX: Self.shadowPadX,
            shadowPadBottom: Self.shadowPadBottom,
            onToggleExpand: { [weak self] in self?.toggleExpand() }
        )
    }

    private func toggleExpand() {
        isExpanded.toggle()
        if isExpanded {
            installOutsideClickMonitor()
        } else {
            removeOutsideClickMonitor()
        }
        refreshView()
        updateFrame(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func collapse() {
        guard isExpanded else { return }
        isExpanded = false
        removeOutsideClickMonitor()
        refreshView()
        updateFrame(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func refreshView() {
        guard let panel, let screen = currentScreen ?? targetScreen() else { return }
        let m = metrics(for: screen)
        if let host = panel.contentView as? NSHostingView<ThemeRoot<NotchPillView>> {
            host.rootView = ThemeRoot { self.makeView(metrics: m) }
        }
    }

    private func updateFrame(animated: Bool) {
        guard let panel, let screen = currentScreen ?? targetScreen() else { return }
        let m = metrics(for: screen)
        let contentW = isExpanded ? m.expandedW : m.collapsedW
        let contentH = isExpanded ? m.expandedH : m.barH
        let padX: CGFloat = isExpanded ? Self.shadowPadX : 0
        let padB: CGFloat = isExpanded ? Self.shadowPadBottom : 0

        let winW = contentW + padX * 2
        let winH = contentH + padB
        let x = screen.frame.midX - winW / 2
        let y = screen.frame.maxY - winH
        let target = NSRect(x: x.rounded(), y: y.rounded(), width: winW.rounded(), height: winH.rounded())

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(target, display: true)
            }
        } else {
            panel.setFrame(target, display: true)
        }
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return }
                let pillRect = panel.frame.insetBy(dx: Self.shadowPadX, dy: 0)
                if !pillRect.contains(NSEvent.mouseLocation) {
                    self.collapse()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let m = clickMonitor {
            NSEvent.removeMonitor(m)
            clickMonitor = nil
        }
    }

    private func tearDown() {
        removeOutsideClickMonitor()
        isExpanded = false
        panel?.orderOut(nil)
        panel = nil
        currentScreen = nil
        if liveClockActive {
            liveClockActive = false
            model.endLiveClock()
        }
    }
}

private final class NotchOverlayPanel: NSPanel {
    init<V: View>(content: V) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        // Never use AppKit's rectangular window shadow on a top-docked notch bezel.
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        contentView = NSHostingView(rootView: ThemeRoot { content })
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct NotchPillView: View {
    @ObservedObject var model: AppModel
    var hardwareNotchWidth: CGFloat
    var barHeight: CGFloat
    var expanded: Bool
    var shadowPadX: CGFloat
    var shadowPadBottom: CGFloat
    var onToggleExpand: () -> Void

    @State private var hovering = false

    private var isBreak: Bool { model.kind.isBreak }
    private var accent: Color { isBreak ? Color(hex: 0x4EB987) : Color(hex: 0xE87461) }
    private var accentHi: Color { isBreak ? Color(hex: 0x82DBB2) : Color(hex: 0xF59E8E) }

    private var modeLabel: String {
        if model.isOvertime { return "OVER" }
        if model.engine.isPaused { return "PAUSED" }
        return isBreak ? "BREAK" : "FOCUS"
    }

    var body: some View {
        let cornerRadius: CGFloat = expanded ? 18 : 10
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: cornerRadius,
            bottomTrailingRadius: cornerRadius,
            topTrailingRadius: 0,
            style: .continuous
        )

        Ticking(clock: model.clock) {
            let over = model.isOvertime
            let timeStr = over
                ? "+\(HistoryMath.clock(model.overtimeElapsed))"
                : HistoryMath.clock(model.remaining)
            let progress = over ? 1.0 : min(1.0, max(0.0, model.fractionLeft))

            VStack(spacing: 0) {
                // Flush top row hugging the physical camera notch
                HStack(spacing: 0) {
                    // Left ear: B1 Bold Pie centered in the left wing (plus mode text when expanded)
                    HStack(spacing: 6) {
                        MiniPieDialGlyph(
                            fraction: progress,
                            isBreak: isBreak,
                            isRunning: model.engine.isRunning,
                            isPaused: model.engine.isPaused,
                            isOvertime: over
                        )
                        .frame(width: 15, height: 15)

                        if expanded {
                            Text(modeLabel)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .tracking(0.6)
                                .foregroundStyle(accentHi)
                        }
                    }
                    .frame(width: expanded ? nil : 48, alignment: .center)
                    .padding(.leading, expanded ? 14 : 4)

                    Spacer(minLength: hardwareNotchWidth > 0 ? max(0, hardwareNotchWidth) : 8)

                    // Right ear: Crisp live countdown centered in the right wing
                    Text(timeStr)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: expanded ? nil : 48, alignment: .center)
                        .padding(.trailing, expanded ? 14 : 4)
                }
                .frame(height: barHeight)
                .contentShape(Rectangle())
                .onTapGesture { onToggleExpand() }

                // Expanded quick controls drawer beneath the camera cutout
                if expanded {
                    HStack(spacing: 7) {
                        notchActionButton(
                            title: model.primaryTitle,
                            symbol: model.engine.isRunning ? "pause.fill" : "play.fill",
                            tint: accent
                        ) {
                            model.toggle()
                        }

                        if model.engine.canDelay && !isBreak {
                            notchActionButton(title: "+5m", symbol: nil, tint: nil) {
                                model.delay()
                            }
                        }

                        notchActionButton(title: "Skip", symbol: "forward.fill", tint: nil) {
                            model.skip()
                        }

                        if model.settings.soundscape != .off {
                            notchActionButton(
                                title: nil,
                                symbol: model.soundscapeMuted ? "speaker.slash.fill" : "waveform",
                                tint: model.soundscapeMuted ? nil : Color(hex: 0x4EB987)
                            ) {
                                model.toggleSoundscapeMute()
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // True OLED black matches the physical MacBook camera notch bezel seamlessly.
            .background(Color.black, in: shape)
            // Progress hairline tucked neatly *inside* the bottom edge so zero chin protrudes below the notch.
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    let inset: CGFloat = expanded ? 18 : 11
                    let trackW = max(8, geo.size.width - inset * 2)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(LinearGradient(colors: [accent, accentHi], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, trackW * progress))
                    }
                    .frame(width: trackW, height: 1.75)
                    .position(x: geo.size.width / 2, y: geo.size.height - 1.5)
                }
                .allowsHitTesting(false)
            }
            .overlay {
                if expanded || hovering {
                    shape.strokeBorder(
                        expanded ? accent.opacity(0.42) : Color.white.opacity(0.14),
                        lineWidth: 0.75
                    )
                }
            }
            .shadow(color: expanded ? Color.black.opacity(0.55) : .clear, radius: 14, y: 8)
            .padding(.horizontal, expanded ? shadowPadX : 0)
            .padding(.bottom, expanded ? shadowPadBottom : 0)
            .onHover { hovering = $0 }
        }
    }

    private func notchActionButton(title: String?, symbol: String?, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .semibold))
                }
                if let title {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Color.white.opacity(0.94))
            .padding(.horizontal, title == nil ? 9 : 11)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(
                    tint?.opacity(0.24) ?? Color.white.opacity(0.09)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    tint?.opacity(0.58) ?? Color.white.opacity(0.15),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }
}

/// Shared crisp vector B1 Bold Pie Dial glyph used in both the Dynamic Notch Pill and Floating Ghost HUD.
struct MiniPieDialGlyph: View {
    var fraction: Double
    var isBreak: Bool
    var isRunning: Bool
    var isPaused: Bool
    var isOvertime: Bool

    var body: some View {
        let pieColor = isBreak ? Color(hex: 0x3DD18B) : Color(hex: 0xFF6B57)
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let dim = min(size.width, size.height)
            let outerR = dim * 0.41
            let pieR = dim * 0.29

            // Outer bold ring
            let ring = Path(ellipseIn: CGRect(x: c.x - outerR, y: c.y - outerR, width: outerR * 2, height: outerR * 2))
            ctx.stroke(ring, with: .color(Color.white.opacity(0.92)), lineWidth: max(1.3, dim * 0.095))

            if isPaused {
                let bw = dim * 0.115
                let bh = dim * 0.39
                let gap = dim * 0.11
                let left = CGRect(x: c.x - gap / 2 - bw, y: c.y - bh / 2, width: bw, height: bh)
                let right = CGRect(x: c.x + gap / 2, y: c.y - bh / 2, width: bw, height: bh)
                ctx.fill(Path(roundedRect: left, cornerRadius: 0.8), with: .color(.white))
                ctx.fill(Path(roundedRect: right, cornerRadius: 0.8), with: .color(.white))
            } else if !isRunning {
                var hand = Path()
                hand.move(to: c)
                hand.addLine(to: CGPoint(x: c.x, y: c.y - outerR * 0.62))
                ctx.stroke(hand, with: .color(Color.white.opacity(0.92)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                let dotR = dim * 0.085
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - dotR, y: c.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(.white))
            } else if isOvertime {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - pieR, y: c.y - pieR, width: pieR * 2, height: pieR * 2)), with: .color(pieColor))
                var plus = Path()
                let arm = pieR * 0.56
                plus.move(to: CGPoint(x: c.x - arm, y: c.y)); plus.addLine(to: CGPoint(x: c.x + arm, y: c.y))
                plus.move(to: CGPoint(x: c.x, y: c.y - arm)); plus.addLine(to: CGPoint(x: c.x, y: c.y + arm))
                ctx.stroke(plus, with: .color(.white), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            } else {
                let f = min(1.0, max(0.04, fraction))
                if f >= 0.99 {
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - pieR, y: c.y - pieR, width: pieR * 2, height: pieR * 2)), with: .color(pieColor))
                } else {
                    var wedge = Path()
                    wedge.move(to: c)
                    wedge.addArc(center: c, radius: pieR, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * f), clockwise: false)
                    wedge.closeSubpath()
                    ctx.fill(wedge, with: .color(pieColor))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
