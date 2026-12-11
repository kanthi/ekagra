import AppKit
import Combine
import EkagraCore
import SwiftUI

/// Always-on-top Floating "Ghost HUD" pill hovering over full-screen IDEs or browsers.
/// Uses a pixel-accurate capsule blur mask, clean SwiftUI shadow apron, and native AppKit
/// first-mouse dragging so it repositions smoothly even while another app is active.
@MainActor
final class GhostHudController {
    private let model: AppModel
    private var panel: GhostHudPanel?
    private var bag = Set<AnyCancellable>()
    private var liveClockActive = false
    private static let originXKey = "ekagra.ghosthud.originX"
    private static let originYKey = "ekagra.ghosthud.originY"

    init(model: AppModel) {
        self.model = model
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.clampPositionToVisibleScreens() }
            .store(in: &bag)
    }

    func sync() {
        let shouldShow = model.settings.ghostHudEnabled && !model.overlayVisible
        if shouldShow {
            if panel == nil {
                createAndShow()
            } else {
                panel?.ignoresMouseEvents = model.settings.ghostHudClickThrough
            }
        } else if panel != nil {
            tearDown()
        }
    }

    private func createAndShow() {
        let view = GhostHudView(model: model)
        let p = GhostHudPanel(content: view)
        p.ignoresMouseEvents = model.settings.ghostHudClickThrough
        p.onPositionCommitted = { origin in
            UserDefaults.standard.set(Double(origin.x), forKey: Self.originXKey)
            UserDefaults.standard.set(Double(origin.y), forKey: Self.originYKey)
        }

        p.contentView?.layoutSubtreeIfNeeded()
        let fitting = p.contentView?.fittingSize ?? NSSize(width: 170, height: 80)
        let size = NSSize(width: max(140, fitting.width), height: max(76, fitting.height))
        let origin = restoredOrigin(for: size)
        p.setFrame(NSRect(origin: origin, size: size), display: true)

        panel = p
        if !liveClockActive {
            liveClockActive = true
            model.beginLiveClock()
        }
        p.orderFrontRegardless()
    }

    private func restoredOrigin(for size: NSSize) -> NSPoint {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.originXKey) != nil,
           defaults.object(forKey: Self.originYKey) != nil {
            let saved = NSPoint(x: defaults.double(forKey: Self.originXKey), y: defaults.double(forKey: Self.originYKey))
            let candidate = NSRect(origin: saved, size: size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(candidate) }) {
                return saved
            }
        }
        // Default: bottom-right corner of main screen (accounting for 22 pt shadow padding)
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        return NSPoint(x: vf.maxX - size.width - 8, y: vf.minY + 8)
    }

    private func clampPositionToVisibleScreens() {
        guard let panel else { return }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
            let origin = restoredOrigin(for: panel.frame.size)
            panel.setFrameOrigin(origin)
        }
    }

    private func tearDown() {
        panel?.orderOut(nil)
        panel = nil
        if liveClockActive {
            liveClockActive = false
            model.endLiveClock()
        }
    }
}

private final class GhostHudPanel: NSPanel {
    var onPositionCommitted: ((NSPoint) -> Void)?

    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var isDraggingWindow = false

    init<V: View>(content: V) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        // Critical: disable WindowServer rectangular shadow so the SwiftUI capsule shadow renders cleanly.
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        let host = FirstMouseHostingView(rootView: ThemeRoot { content })
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragStartMouse = NSEvent.mouseLocation
            dragStartOrigin = frame.origin
            isDraggingWindow = false
            super.sendEvent(event)

        case .leftMouseDragged:
            if let startMouse = dragStartMouse, let startOrigin = dragStartOrigin {
                let cur = NSEvent.mouseLocation
                let dx = cur.x - startMouse.x
                let dy = cur.y - startMouse.y
                if !isDraggingWindow && hypot(dx, dy) >= 3.0 {
                    isDraggingWindow = true
                    NSCursor.closedHand.push()
                }
                if isDraggingWindow {
                    let next = NSPoint(x: (startOrigin.x + dx).rounded(), y: (startOrigin.y + dy).rounded())
                    setFrameOrigin(next)
                    return
                }
            }
            super.sendEvent(event)

        case .leftMouseUp:
            let wasDragging = isDraggingWindow
            if wasDragging {
                NSCursor.pop()
                onPositionCommitted?(frame.origin)
            }
            dragStartMouse = nil
            dragStartOrigin = nil
            isDraggingWindow = false
            if !wasDragging {
                super.sendEvent(event)
            }

        default:
            super.sendEvent(event)
        }
    }
}

/// Ensures single-click hover buttons and dragging work immediately even when another app is focused.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// `NSVisualEffectView` masked to a true pill capsule via `maskImage` so macOS never leaks rectangular blur edges.
private struct CapsuleBehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> MaskedCapsuleVisualEffectView {
        let v = MaskedCapsuleVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }

    func updateNSView(_ v: MaskedCapsuleVisualEffectView, context: Context) {
        v.updateMaskIfNeeded()
    }
}

private final class MaskedCapsuleVisualEffectView: NSVisualEffectView {
    private var lastMaskSize: NSSize = .zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        updateMaskIfNeeded()
    }

    func updateMaskIfNeeded() {
        let size = bounds.size
        guard size.width > 2, size.height > 2, size != lastMaskSize else { return }
        lastMaskSize = size
        let r = min(size.width, size.height) / 2
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        maskImage = img
    }
}

private struct GhostHudView: View {
    @ObservedObject var model: AppModel
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isBreak: Bool { model.kind.isBreak }
    private var accent: Color { isBreak ? Color(hex: 0x4EB987) : Color(hex: 0xE87461) }

    var body: some View {
        let restOpacity = model.settings.ghostHudOpacity
        let activeHover = hovering && !model.settings.ghostHudClickThrough
        let effectiveOpacity = activeHover ? 1.0 : restOpacity

        Ticking(clock: model.clock) {
            let over = model.isOvertime
            let timeStr = over
                ? "+\(HistoryMath.clock(model.overtimeElapsed))"
                : HistoryMath.clock(model.remaining)
            let progress = over ? 1.0 : min(1.0, max(0.0, model.fractionLeft))

            HStack(spacing: 9) {
                MiniPieDialGlyph(
                    fraction: progress,
                    isBreak: isBreak,
                    isRunning: model.engine.isRunning,
                    isPaused: model.engine.isPaused,
                    isOvertime: over
                )
                .frame(width: 17, height: 17)

                Text(timeStr)
                    .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.95))

                if model.settings.sessionTagsEnabled && !model.activeSessionTag.isEmpty {
                    Rectangle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 1, height: 13)
                    Text(model.activeSessionTag)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                }

                if activeHover {
                    HStack(spacing: 4) {
                        Button {
                            model.toggle()
                        } label: {
                            Image(systemName: model.engine.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(accent.opacity(0.34), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help(model.primaryTitle)

                        Button {
                            model.skip()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Skip")
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                ZStack {
                    CapsuleBehindWindowBlur()
                    Capsule().fill(Color(hex: 0x0C1018).opacity(0.62))
                }
                .clipShape(Capsule())
            }
            .overlay(
                Capsule().strokeBorder(
                    activeHover ? accent.opacity(0.64) : Color.white.opacity(0.20),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(activeHover ? 0.36 : 0.22), radius: 10, y: 4)
            .opacity(effectiveOpacity)
            .scaleEffect(activeHover && !reduceMotion ? 1.02 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: activeHover)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
            // Generous transparent apron around the pill so its drop shadow never clips at window bounds.
            .padding(22)
        }
    }
}
