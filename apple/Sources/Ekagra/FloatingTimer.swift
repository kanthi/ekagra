import AppKit
import ColorSync
import Combine
import EkagraCore
import SwiftUI

/// A nonactivating glass timer that follows the user across Spaces.
@MainActor
final class FloatingTimerController {
    private let model: AppModel
    private var panel: TimerPanel?
    private var bag = Set<AnyCancellable>()
    private static let originXKey = "ekagra.ghosthud.originX"
    private static let originYKey = "ekagra.ghosthud.originY"

    private static let placementKey = "ekagra.ghosthud.placement"
    private var movement: AnyCancellable?
    private var visibility: AnyCancellable?
    private var clockActive = false
    private var sessionActive = true

    private func updateClock() {
        let visible = sessionActive && panel?.occlusionState.contains(.visible) == true
        guard clockActive != visible else { return }
        clockActive = visible
        if visible { model.beginLiveClock() } else { model.endLiveClock() }
    }

    init(model: AppModel) {
        self.model = model
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                self?.sessionActive = notification.name == NSWorkspace.sessionDidBecomeActiveNotification
                self?.updateClock()
            }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.screensDidWakeNotification),
                   workspace.publisher(for: NSWorkspace.didWakeNotification),
                   workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .merge(with: workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.clampPositionToVisibleScreens() }
            .store(in: &bag)
    }

    func sync() {
        let visible = model.settings.ghostHudEnabled && !model.overlayVisible
        if !visible || panel?.compact != model.settings.ghostHudCompact {
            if let panel {
                movement = nil
                panel.orderOut(nil)
                self.panel = nil
                visibility = nil
                updateClock()
            }
        }
        guard visible else { return }
        if panel == nil { createAndShow() }
        panel?.updateInteraction(model.settings)
    }

    private func createAndShow() {
        let p = TimerPanel(model: model)
        p.onPositionCommitted = { [weak self] frame in self?.remember(frame) }
        let origin = restoredOrigin(for: p.frame.size)
        p.setFrameOrigin(origin)
        // Migrate the old global coordinates and pin the initial default to its display.
        if UserDefaults.standard.object(forKey: Self.placementKey) == nil {
            remember(NSRect(origin: origin, size: p.frame.size))
        }
        panel = p
        // WindowServer may move the panel during unlock without a display change.
        movement = NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: p)
            .filter { [weak p] _ in p?.isDraggingTimer == false }
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.clampPositionToVisibleScreens() }
        visibility = NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: p)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateClock() }
        p.orderFrontRegardless()
        updateClock()
    }

    private func remember(_ frame: NSRect) {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) else { return }
        let origin = screen.timerBounds.clampedOrigin(for: frame)
        UserDefaults.standard.set([
            "display": screen.timerDisplayID,
            "x": Double(origin.x - screen.frame.minX),
            "y": Double(origin.y - screen.frame.minY)
        ], forKey: Self.placementKey)
    }

    private func restoredOrigin(for size: NSSize) -> NSPoint {
        let defaults = UserDefaults.standard
        if let saved = defaults.dictionary(forKey: Self.placementKey),
           let id = saved["display"] as? String,
           let x = saved["x"] as? Double, let y = saved["y"] as? Double {
            // Temporary display loss or a smaller desktop must never overwrite the preferred position.
            if let screen = NSScreen.screens.first(where: { $0.timerDisplayID == id }) ?? NSScreen.screens.first {
                let point = NSPoint(x: screen.frame.minX + x, y: screen.frame.minY + y)
                return screen.timerBounds.clampedOrigin(for: NSRect(origin: point, size: size))
            }
        } else if defaults.object(forKey: Self.originXKey) != nil,
           defaults.object(forKey: Self.originYKey) != nil {
            let saved = NSPoint(x: defaults.double(forKey: Self.originXKey), y: defaults.double(forKey: Self.originYKey))
            let candidate = NSRect(origin: saved, size: size)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: candidate.midX, y: candidate.midY)) }) {
                return screen.timerBounds.clampedOrigin(for: candidate)
            }
        }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        return NSPoint(x: vf.maxX - size.width - 24, y: vf.minY + 24)
    }

    private func clampPositionToVisibleScreens() {
        guard let panel, !panel.isDraggingTimer, !NSScreen.screens.isEmpty else { return }
        let origin = restoredOrigin(for: panel.frame.size)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }
}

private extension NSScreen {
    // visibleFrame excludes the whole Dock strip, including the space beside its icons.
    // Keep the menu bar clear but allow placement all the way to the other three edges.
    var timerBounds: NSRect {
        var bounds = frame
        bounds.size.height = visibleFrame.maxY - frame.minY
        return bounds
    }

    var timerDisplayID: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
            return localizedName
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

private extension NSRect {
    func clampedOrigin(for rect: NSRect) -> NSPoint {
        NSPoint(x: max(minX, min(rect.minX, maxX - rect.width)),
                y: max(minY, min(rect.minY, maxY - rect.height)))
    }
}

private final class TimerPanel: NSPanel {
    let compact: Bool
    var onPositionCommitted: ((NSRect) -> Void)?
    private var restingOpacity: CGFloat = 1
    private var hovering = false
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private(set) var isDraggingTimer = false

    init(model: AppModel) {
        compact = model.settings.ghostHudCompact
        let bounds = NSRect(x: 0, y: 0, width: compact ? 124 : 168, height: compact ? 36 : 44)
        super.init(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true

        let host = TimerHostingView(rootView: FloatingTimer(model: model, compact: compact) { [weak self] inside in
            self?.hovering = inside
            self?.updateOpacity()
        })
        host.sizingOptions = []
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.style = .clear
            glass.cornerRadius = bounds.height / 2
            glass.contentView = host
            contentView = glass
        } else {
            let blur = NSVisualEffectView(frame: bounds)
            blur.material = .underWindowBackground
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.maskImage = NSImage(size: bounds.size, flipped: false) { rect in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
                return true
            }
            blur.addSubview(host)
            contentView = blur
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        // Allow crossing display boundaries during a drag. Clamp on release.
        guard !isDraggingTimer, let screen else { return frameRect }
        return NSRect(origin: screen.timerBounds.clampedOrigin(for: frameRect), size: frameRect.size)
    }

    func updateInteraction(_ settings: EkagraSettings) {
        ignoresMouseEvents = settings.ghostHudClickThrough
        restingOpacity = settings.ghostHudOpacity
        if ignoresMouseEvents { hovering = false }
        updateOpacity()
    }

    private func updateOpacity() {
        let opaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        alphaValue = opaque || (hovering && !ignoresMouseEvents) ? 1 : restingOpacity
    }

    // Reserve the ends for buttons. Dragging the digits never triggers an action.
    override func sendEvent(_ event: NSEvent) {
        let dragArea: ClosedRange<CGFloat> = compact ? 36...frame.width : 42...(frame.width - 42)
        switch event.type {
        case .leftMouseDown where dragArea.contains(event.locationInWindow.x):
            dragStart = (NSEvent.mouseLocation, frame.origin)
            isDraggingTimer = false
        case .leftMouseDragged where dragStart != nil:
            guard let start = dragStart else { return }
            let mouse = NSEvent.mouseLocation
            let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
            guard isDraggingTimer || hypot(dx, dy) >= 3 else { return }
            isDraggingTimer = true
            setFrameOrigin(NSPoint(x: (start.origin.x + dx).rounded(), y: (start.origin.y + dy).rounded()))
        case .leftMouseUp where dragStart != nil:
            if isDraggingTimer, let screen {
                setFrameOrigin(screen.timerBounds.clampedOrigin(for: frame))
                onPositionCommitted?(frame)
            }
            dragStart = nil
            isDraggingTimer = false
        default:
            super.sendEvent(event)
        }
    }
}

private final class TimerHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct FloatingTimer: View {
    @ObservedObject var model: AppModel
    let compact: Bool
    let onHoverChange: (Bool) -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovering = false

    var body: some View {
        let interactive = !model.settings.ghostHudClickThrough
        let active = hovering && interactive
        let strong = reduceTransparency || contrast == .increased
        let accent = model.kind.isBreak ? Color(hex: 0x7CF1C4) : Color(hex: 0xFFAB96)
        HStack(spacing: 0) {
            Button { model.toggle() } label: {
                ZStack {
                    Circle().stroke(.white.opacity(0.27), lineWidth: 1.6)
                    Ticking(clock: model.clock) {
                        Circle().trim(from: 0, to: model.isOvertime ? 1 : max(0, min(1, model.fractionLeft)))
                            .stroke(accent, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    Image(systemName: model.isOvertime ? "cup.and.saucer.fill" : model.engine.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 9, weight: .semibold))
                }
                .frame(width: compact ? 20 : 24, height: compact ? 20 : 24)
                .frame(width: compact ? 28 : 32, height: 36)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(model.primaryTitle)
            .help(model.primaryTitle)

            Ticking(clock: model.clock) {
                let time = HistoryMath.clock(model.isOvertime ? model.overtimeElapsed : model.remaining)
                VectorClockCanvas(clockString: time, prefix: model.isOvertime ? "+" : nil,
                                  height: compact ? 15 : 18, accent: accent, style: .dotMatrix,
                                  fg: .white, dim: .white, dark: true, glow: 0,
                                  widthLimit: compact ? 68 : 76, boldDots: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("\(model.kind.title), \(model.isOvertime ? "overtime" : "remaining") \(time)")
            }

            if !compact {
                Button { model.skip() } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 12, weight: .medium))
                        .opacity(active || strong ? 1 : 0.72)
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(active ? 0.16 : 0), in: Circle())
                        .frame(width: 32, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Skip interval")
                .help("Skip interval")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
        .padding(.leading, compact ? 8 : 10)
        .padding(.trailing, compact ? 12 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Capsule().fill(.black.opacity(strong ? 1 : 0.22))
            Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.08), .white.opacity(0.36)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
        }
        .contentShape(Capsule())
        .onHover { inside in
            hovering = inside
            onHoverChange(inside)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: active)
    }
}
