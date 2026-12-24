import AppKit
import ColorSync
import Combine
import EkagraCore
import SwiftUI

/// A nonactivating glass timer that follows the user across Spaces.
@MainActor
final class FloatingTimerController {
    private let model: AppModel
    private let defaults: UserDefaults
    private var panel: TimerPanel?
    private var store: FloatingTimerPlacementStore
    private var currentDisplayID: String?
    private var hasMigrated: Bool
    private var bag = Set<AnyCancellable>()
    private static let placementsKey = "ekagra.ghosthud.placements.v2"
    private static let legacyPlacementKey = "ekagra.ghosthud.placement"
    private static let legacyOriginXKey = "ekagra.ghosthud.originX"
    private static let legacyOriginYKey = "ekagra.ghosthud.originY"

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

    init(model: AppModel, defaults: UserDefaults = .standard) {
        self.model = model
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.placementsKey),
           let decoded = FloatingTimerPlacementStore.decode(data) {
            self.store = decoded
            self.hasMigrated = true
        } else {
            self.store = FloatingTimerPlacementStore()
            self.hasMigrated = false
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self else { return }
                let active = notification.name == NSWorkspace.sessionDidBecomeActiveNotification
                if !active {
                    self.panel?.cancelDrag()
                }
                self.sessionActive = active
                self.updateClock()
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.screensDidWakeNotification),
                   workspace.publisher(for: NSWorkspace.didWakeNotification),
                   workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .merge(with: workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.reconcilePosition() }
            .store(in: &bag)
    }

    func sync() {
        let visible = model.settings.ghostHudEnabled && !model.overlayVisible
        if !visible || panel?.compact != model.settings.ghostHudCompact {
            if let panel {
                movement = nil
                visibility = nil
                panel.onDragCommitted = nil
                panel.onDragCancelled = nil
                self.panel = nil
                panel.orderOut(nil)
                updateClock()
            }
        }
        guard visible else { return }
        if panel == nil { createAndShow() }
        panel?.updateInteraction(model.settings)
    }

    func resetPlacements() {
        store = FloatingTimerPlacementStore()
        hasMigrated = true
        currentDisplayID = nil
        defaults.removeObject(forKey: Self.placementsKey)
        defaults.removeObject(forKey: Self.legacyPlacementKey)
        defaults.removeObject(forKey: Self.legacyOriginXKey)
        defaults.removeObject(forKey: Self.legacyOriginYKey)
        reconcilePosition()
    }

    private func createAndShow() {
        let screens = NSScreen.ekagraScreenDescriptors()
        guard !screens.isEmpty else { return }

        let p = TimerPanel(model: model)
        let itemSize = PlacementSize(p.frame.size)
        migrateIfNeeded(itemSize: itemSize, screens: screens)
        if let resolved = store.resolve(for: itemSize, in: screens, currentDisplayID: currentDisplayID) {
            currentDisplayID = resolved.displayID
            p.moveProgrammatically(to: resolved.origin.nsPoint, force: true)
        }

        p.onDragCommitted = { [weak self] frame in
            self?.commitDrag(frame)
        }
        p.onDragCancelled = { [weak self] in
            self?.reconcilePosition()
        }
        panel = p

        // WindowServer may move the panel during unlock or display reconfiguration.
        movement = NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: p)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification, object: p))
            .filter { [weak p] _ in
                guard let p else { return false }
                return !p.isDraggingTimer && !p.isProgrammaticMove
            }
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.reconcilePosition() }
        visibility = NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: p)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateClock() }
        p.orderFrontRegardless()
        updateClock()
    }

    private func migrateIfNeeded(itemSize: PlacementSize, screens: [ScreenDescriptor]) {
        guard !hasMigrated, !screens.isEmpty else { return }
        hasMigrated = true

        let v1: LegacyPlacementV1? = {
            guard let saved = defaults.dictionary(forKey: Self.legacyPlacementKey),
                  let display = saved["display"] as? String,
                  let x = (saved["x"] as? NSNumber)?.doubleValue,
                  let y = (saved["y"] as? NSNumber)?.doubleValue else {
                return nil
            }
            return LegacyPlacementV1(display: display, x: x, y: y)
        }()

        let v0: LegacyPlacementV0? = {
            guard defaults.object(forKey: Self.legacyOriginXKey) != nil,
                  defaults.object(forKey: Self.legacyOriginYKey) != nil else {
                return nil
            }
            return LegacyPlacementV0(
                x: defaults.double(forKey: Self.legacyOriginXKey),
                y: defaults.double(forKey: Self.legacyOriginYKey)
            )
        }()

        if store.migrate(v1: v1, v0: v0, itemSize: itemSize, in: screens) {
            persistStore()
        }
    }

    private func persistStore() {
        if let data = store.encoded() {
            defaults.set(data, forKey: Self.placementsKey)
        }
    }

    private func commitDrag(_ frame: NSRect) {
        let screens = NSScreen.ekagraScreenDescriptors()
        guard !screens.isEmpty else { return }
        if let resolved = store.recordPlacement(frame: PlacementRect(frame), in: screens) {
            currentDisplayID = resolved.displayID
            persistStore()
            panel?.moveProgrammatically(to: resolved.origin.nsPoint)
        }
    }

    private func reconcilePosition() {
        let screens = NSScreen.ekagraScreenDescriptors()
        guard !screens.isEmpty else { return }
        guard let panel else {
            if model.settings.ghostHudEnabled && !model.overlayVisible {
                sync()
            }
            return
        }
        if panel.hasPendingDrag {
            if (NSEvent.pressedMouseButtons & 1) == 0 {
                panel.cancelDrag(notify: false)
            } else {
                return
            }
        }
        let itemSize = PlacementSize(panel.frame.size)
        migrateIfNeeded(itemSize: itemSize, screens: screens)
        guard let resolved = store.resolve(for: itemSize, in: screens, currentDisplayID: currentDisplayID) else {
            return
        }
        currentDisplayID = resolved.displayID
        panel.moveProgrammatically(to: resolved.origin.nsPoint)
    }
}

private extension PlacementPoint {
    var nsPoint: NSPoint { NSPoint(x: x, y: y) }
}

private extension PlacementSize {
    init(_ size: NSSize) {
        self.init(width: Double(size.width), height: Double(size.height))
    }
}

private extension PlacementRect {
    init(_ rect: NSRect) {
        self.init(
            x: Double(rect.origin.x),
            y: Double(rect.origin.y),
            width: Double(rect.size.width),
            height: Double(rect.size.height)
        )
    }
}

private extension NSScreen {
    static func ekagraScreenDescriptors() -> [ScreenDescriptor] {
        let screens = NSScreen.screens
        let primary = screens.first
        var descriptors = screens.compactMap { screen in
            screen.ekagraScreenDescriptor(isMain: screen == primary)
        }

        // Deterministically disambiguate any colliding fallback IDs by geometry order (minX, minY).
        var indicesByID: [String: [Int]] = [:]
        for index in descriptors.indices {
            indicesByID[descriptors[index].id, default: []].append(index)
        }
        for (rawID, indices) in indicesByID where indices.count > 1 {
            let sorted = indices.sorted { lhs, rhs in
                let lf = descriptors[lhs].frame
                let rf = descriptors[rhs].frame
                if lf.minX != rf.minX { return lf.minX < rf.minX }
                if lf.minY != rf.minY { return lf.minY < rf.minY }
                return lhs < rhs
            }
            for (rank, index) in sorted.enumerated() {
                descriptors[index].id = "\(rawID)#\(rank + 1)"
            }
        }
        return descriptors
    }

    func ekagraScreenDescriptor(isMain: Bool) -> ScreenDescriptor? {
        let frameRect = PlacementRect(frame)
        let visibleRect = PlacementRect(visibleFrame)
        guard frameRect.isFinite,
              visibleRect.isFinite,
              frameRect.size.width >= 1,
              frameRect.size.height >= 1 else {
            return nil
        }

        let cgID = (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        let isBuiltin = cgID.map { CGDisplayIsBuiltin($0) != 0 } ?? false

        var hardwareKey: String?
        var modelKey: String?
        if isBuiltin {
            hardwareKey = "builtin"
        } else if let cgID {
            let vendor = CGDisplayVendorNumber(cgID)
            let model = CGDisplayModelNumber(cgID)
            let serial = CGDisplaySerialNumber(cgID)
            if vendor != 0 && model != 0 {
                modelKey = "model:\(vendor):\(model)"
                let validSerial = serial != 0 && serial != 0x01010101 && serial != 0xFFFFFFFF
                if validSerial {
                    hardwareKey = "edid:\(vendor):\(model):\(serial)"
                }
            }
        }

        let uuidString: String? = cgID.flatMap { id in
            CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
        }.map { CFUUIDCreateString(nil, $0) as String }

        let name = localizedName.isEmpty ? nil : localizedName
        let displayID = uuidString ?? hardwareKey ?? "name:\(localizedName)"

        return ScreenDescriptor(
            id: displayID,
            hardwareKey: hardwareKey,
            modelKey: modelKey,
            localizedName: name,
            frame: frameRect,
            visibleFrame: visibleRect,
            topSafeInset: Double(safeAreaInsets.top),
            isMain: isMain,
            isBuiltin: isBuiltin
        )
    }
}

private final class TimerPanel: NSPanel {
    let compact: Bool
    var onDragCommitted: ((NSRect) -> Void)?
    var onDragCancelled: (() -> Void)?
    private var restingOpacity: CGFloat = 1
    private var hovering = false
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    nonisolated(unsafe) private var globalMouseUpMonitor: Any?
    private(set) var isDraggingTimer = false
    private(set) var isProgrammaticMove = false
    var hasPendingDrag: Bool { dragStart != nil || isDraggingTimer }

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

    deinit {
        if let monitor = globalMouseUpMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func orderOut(_ sender: Any?) {
        cancelDrag()
        super.orderOut(sender)
    }

    func moveProgrammatically(to origin: NSPoint, force: Bool = false) {
        if !force, abs(frame.origin.x - origin.x) <= 0.5 && abs(frame.origin.y - origin.y) <= 0.5 {
            return
        }
        isProgrammaticMove = true
        defer { isProgrammaticMove = false }
        setFrame(NSRect(origin: origin, size: frame.size), display: true)
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        // Allow crossing display boundaries during drags and cross-display programmatic restores.
        if isDraggingTimer || isProgrammaticMove {
            return frameRect
        }
        let descriptors = NSScreen.ekagraScreenDescriptors()
        let rect = PlacementRect(frameRect)
        let target = FloatingTimerPlacementStore.targetScreen(for: rect, in: descriptors)
            ?? screen.flatMap { $0.ekagraScreenDescriptor(isMain: $0 == NSScreen.screens.first) }
        guard let target else { return frameRect }
        let clamped = target.timerBounds.clampedOrigin(for: rect.size, proposed: rect.origin)
        return NSRect(x: clamped.x, y: clamped.y, width: frameRect.width, height: frameRect.height)
    }

    func updateInteraction(_ settings: EkagraSettings) {
        ignoresMouseEvents = settings.ghostHudClickThrough
        restingOpacity = settings.ghostHudOpacity
        if ignoresMouseEvents {
            hovering = false
            cancelDrag()
        }
        updateOpacity()
    }

    func cancelDrag(notify: Bool = true) {
        guard dragStart != nil || isDraggingTimer || globalMouseUpMonitor != nil else { return }
        let wasDragging = isDraggingTimer
        dragStart = nil
        isDraggingTimer = false
        removeGlobalMouseUpMonitor()
        if notify && wasDragging {
            onDragCancelled?()
        }
    }

    private func installGlobalMouseUpMonitor() {
        removeGlobalMouseUpMonitor()
        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finishDragIfNeeded()
            }
        }
    }

    private func removeGlobalMouseUpMonitor() {
        if let monitor = globalMouseUpMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseUpMonitor = nil
        }
    }

    private func finishDragIfNeeded() {
        guard dragStart != nil else { return }
        let wasDragging = isDraggingTimer
        dragStart = nil
        isDraggingTimer = false
        removeGlobalMouseUpMonitor()
        if wasDragging {
            onDragCommitted?(frame)
        }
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
            installGlobalMouseUpMonitor()
        case .leftMouseDown:
            if dragStart != nil {
                cancelDrag()
            }
            super.sendEvent(event)
        case .leftMouseDragged where dragStart != nil:
            guard (NSEvent.pressedMouseButtons & 1) != 0 else {
                finishDragIfNeeded()
                return
            }
            guard let start = dragStart else { return }
            let mouse = NSEvent.mouseLocation
            let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
            guard isDraggingTimer || hypot(dx, dy) >= 3 else { return }
            isDraggingTimer = true
            setFrameOrigin(NSPoint(x: (start.origin.x + dx).rounded(), y: (start.origin.y + dy).rounded()))
        case .leftMouseUp where dragStart != nil:
            finishDragIfNeeded()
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
