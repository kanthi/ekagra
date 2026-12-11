import AppKit
import Combine
import EkagraCore
import SwiftUI

/// The menu-bar item: left click opens the glass panel, right click (or Control-click) the short native menu.
@MainActor
final class StatusItemController: NSObject {
    private let model: AppModel
    private let windows: WindowManager
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: FloatingPanel?
    private var clickMonitor: Any?
    private var bag = Set<AnyCancellable>()
    private var lastTitle = ""
    private var lastFont: TimerFont?

    init(model: AppModel, windows: WindowManager) {
        self.model = model
        self.windows = windows
        super.init()
        if let b = item.button {
            b.target = self
            b.action = #selector(clicked)
            b.sendAction(on: [.leftMouseDown, .rightMouseDown])
            b.imagePosition = .imageLeading
        }
        // $now fires before the value is stored, so use the time it carries
        model.clock.$now.sink { [weak self] now in self?.refresh(at: now) }.store(in: &bag)
        refresh()
    }

    /// Updates the item only where something changed: the title once a second, the glyph when its
    /// (cached, quantised) image changes.
    func refresh(at now: Date? = nil) {
        guard let b = item.button else { return }
        let now = now ?? model.now
        let engine = model.engine
        let isOvertime = engine.isOvertime
        let dotFraction = engine.fractionLeft(at: now)
        let glyph: Glyph.State
        if engine.isPaused {
            glyph = .paused
        } else if !engine.isRunning {
            glyph = .idle
        } else if isOvertime {
            glyph = .overtime
        } else if engine.kind.isBreak {
            glyph = .rest(fraction: dotFraction)
        } else {
            glyph = .focus(fraction: dotFraction)
        }

        let display = model.settings.menuBarDisplay
        let waitingText: String
        if isOvertime {
            waitingText = "+\(HistoryMath.clock(engine.overtimeElapsed(at: now)))"
        } else if engine.phase == .ready && engine.justFinished != nil {
            waitingText = engine.kind.isBreak ? "Break" : "Focus"
        } else {
            waitingText = HistoryMath.clock(engine.remaining(at: now))
        }
        let title = display == .glyphOnly ? "" : waitingText
        let image = display == .timeOnly ? nil : Glyph.image(glyph)
        if b.image !== image { b.image = image }
        let fontChoice = model.settings.timerFont
        if title != lastTitle || fontChoice != lastFont {
            lastTitle = title
            lastFont = fontChoice
            b.attributedTitle = NSAttributedString(string: title.isEmpty ? "" : " " + title, attributes: [
                .font: Self.menuBarFont(for: fontChoice),
            ])
        }
        let axTime: String
        if isOvertime {
            axTime = "overtime \(HistoryMath.clock(engine.overtimeElapsed(at: now)))"
        } else if model.breakDeferredForCall {
            axTime = "paused during call"
        } else if NSWorkspace.shared.isVoiceOverEnabled || engine.phase == .ready {
            axTime = waitingText
        } else {
            let mins = max(0, Int((engine.remaining(at: now) / 60).rounded(.up)))
            axTime = "\(mins) min"
        }
        let label = "Ekagra, \(engine.kind.title), \(axTime)"
        if label != lastLabel { lastLabel = label; b.setAccessibilityLabel(label) }
    }
    private var lastLabel = ""
    private static func menuBarFont(for choice: TimerFont) -> NSFont {
        let size = NSFont.systemFontSize
        let base: NSFont
        let design: NSFontDescriptor.SystemDesign
        switch choice {
        case .rounded:
            base = .monospacedDigitSystemFont(ofSize: size, weight: .medium)
            design = .rounded
        case .ultraLight:
            base = .monospacedDigitSystemFont(ofSize: size, weight: .light)
            design = .default
        case .mono, .dotMatrix, .hairline:
            base = .monospacedDigitSystemFont(ofSize: size, weight: .regular)
            design = .monospaced
        case .serif:
            base = .monospacedDigitSystemFont(ofSize: size, weight: .regular)
            design = .serif
        }
        guard design != .default, let desc = base.fontDescriptor.withDesign(design) else { return base }
        return NSFont(descriptor: desc, size: size) ?? base
    }

    @objc private func clicked() {
        let ev = NSApp.currentEvent
        let isRight = ev?.type == .rightMouseDown || ev?.type == .rightMouseUp || ev?.modifierFlags.contains(.control) == true
        let justClosed = ProcessInfo.processInfo.systemUptime - lastClosedUptime < 0.25
        if isRight {
            if menuPanel?.isVisible == true {
                closeMenu()
            } else if justClosed && lastClosedKind == .menu {
                return
            } else {
                showMenu()
            }
        } else {
            if panel?.isVisible == true {
                closePanel()
            } else if menuPanel?.isVisible == true {
                closeMenu()
            } else if justClosed && lastClosedKind == .panel {
                return
            } else {
                showPanel()
            }
        }
    }

    // MARK: Panel and drop-down

    private enum ClosedKind { case none, panel, menu }
    private var menuPanel: FloatingPanel?
    private var panelClockActive = false
    private var menuClockActive = false
    private var lastClosedUptime: TimeInterval = 0
    private var lastClosedKind: ClosedKind = .none

    private var statusButtonScreenRect: NSRect? {
        guard let b = item.button, let bw = b.window else { return nil }
        return bw.convertToScreen(b.convert(b.bounds, to: nil))
    }

    private var cursorOverStatusButton: Bool {
        statusButtonScreenRect?.contains(NSEvent.mouseLocation) == true
    }

    func togglePanel() { panel?.isVisible == true ? closePanel() : showPanel() }

    func showPanel() {
        closeMenu()
        if panel == nil {
            let p = FloatingPanel(content: PanelView(model: model,
                                                     openHistory: { [weak self] in self?.closePanel(); self?.windows.showHistory() },
                                                     openSettings: { [weak self] in self?.closePanel(); self?.windows.showSettings() }))
            p.onClose = { [weak self] in self?.closePanel() }
            p.shouldIgnoreResignKey = { [weak self] in self?.cursorOverStatusButton == true }
            panel = p
        }
        if !panelClockActive {
            panelClockActive = true
            model.beginLiveClock()
        }
        if let panel { present(panel) }
    }

    /// Drops the panel rather than keeping it hidden, so a closed panel doesn't follow the clock.
    /// It is rebuilt on the next click.
    func closePanel() {
        guard panel != nil else { return }
        panel?.orderOut(nil)
        panel = nil
        if panelClockActive {
            panelClockActive = false
            model.endLiveClock()
        }
        lastClosedUptime = ProcessInfo.processInfo.systemUptime
        lastClosedKind = .panel
        dropMonitor()
    }

    func showMenu() {
        closePanel()
        closeMenu()
        let p = FloatingPanel(content: MenuView(model: model, lines: menuLines(), close: { [weak self] in self?.closeMenu() }))
        p.onClose = { [weak self] in self?.closeMenu() }
        p.shouldIgnoreResignKey = { [weak self] in self?.cursorOverStatusButton == true }
        menuPanel = p
        if !menuClockActive {
            menuClockActive = true
            model.beginLiveClock()
        }
        present(p)
    }

    func closeMenu() {
        guard menuPanel != nil else { return }
        menuPanel?.orderOut(nil)
        menuPanel = nil
        if menuClockActive {
            menuClockActive = false
            model.endLiveClock()
        }
        lastClosedUptime = ProcessInfo.processInfo.systemUptime
        lastClosedKind = .menu
        dropMonitor()
    }

    /// Drops a panel under the menu-bar item. The card has 36 pt of shadow room on each side.
    private func present(_ p: FloatingPanel) {
        guard let b = item.button, let bw = b.window else { return }
        p.contentView?.layoutSubtreeIfNeeded()
        var size = p.contentView?.fittingSize ?? .zero
        if size.width < 50 || size.height < 50 { size = NSSize(width: 412, height: 340) }
        let anchor = bw.convertToScreen(b.convert(b.bounds, to: nil))
        var x = anchor.midX - size.width / 2
        if let screen = bw.screen { x = min(max(x, screen.visibleFrame.minX - 30), screen.visibleFrame.maxX - size.width + 30) }
        p.setFrame(NSRect(x: x, y: anchor.minY - size.height + 30, width: size.width, height: size.height), display: true)
        NSApp.activate(ignoringOtherApps: true)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            p.alphaValue = 1
            p.makeKeyAndOrderFront(nil)
        } else {
            p.alphaValue = 0
            p.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup {
                $0.duration = 0.12
                p.animator().alphaValue = 1
            }
        }
        b.highlight(true)
        dropMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.cursorOverStatusButton else { return }
                self.closePanel()
                self.closeMenu()
            }
        }
    }

    private func dropMonitor() {
        if panel?.isVisible != true, menuPanel?.isVisible != true { item.button?.highlight(false) }
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
    }

    private func menuLines() -> [MenuLine] {
        // HIG Menus: title-style capitalization, no articles, icons for every item in a group or none.
        // Start/Pause shows the global shortcut, not ⌘P, which belongs to Print.
        let s = model.settings
        let primarySymbol = model.isOvertime ? "cup.and.saucer.fill" : (model.engine.isRunning ? "pause.fill" : "play.fill")
        var l: [MenuLine] = [
            MenuLine(title: "Today · \(model.today.focusCount) focus · \(HistoryMath.duration(minutes: model.today.minutes))"),
            MenuLine(title: model.sync.shortStatus(s.syncMethod, iCloud: model.store.status),
                     separatorAfter: !model.breakDeferredForCall && !model.pausedForIdle),
        ]
        if model.breakDeferredForCall {
            l.append(MenuLine(title: "Break paused during call", separatorAfter: !model.pausedForIdle))
        }
        if model.pausedForIdle {
            l.append(MenuLine(title: "Paused while away", separatorAfter: true))
        }
        l += [
            MenuLine(title: model.primaryTitle, shortcut: s.shortcut(for: .toggle)?.display ?? "",
                     symbol: primarySymbol, action: { [weak self] in self?.model.toggle() }),
            MenuLine(title: model.kind.isBreak ? "Skip Break" : "Skip to Break", shortcut: s.shortcut(for: .skip)?.display ?? "",
                     symbol: "forward.fill", action: { [weak self] in self?.model.skip() }),
            MenuLine(title: "Restart Interval", enabled: model.engine.canRestart, symbol: "arrow.counterclockwise", action: { [weak self] in self?.model.restart() }),
        ]
        if model.engine.canResetCycle {
            l.append(MenuLine(title: "Reset Cycle", symbol: "arrow.counterclockwise.circle", action: { [weak self] in self?.model.resetCycle() }))
        }
        if model.engine.canDelay {
            let left = TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak
            l.append(MenuLine(title: "Add 5 Minutes", shortcut: s.shortcut(for: .delay)?.display ?? "", hint: "\(left) left",
                              symbol: "plus.circle", action: { [weak self] in self?.model.delay() }))
        }
        if s.soundscape != .off {
            l.append(MenuLine(
                title: model.soundscapeMuted ? "Unmute \(s.soundscape.title)" : "Mute \(s.soundscape.title)",
                symbol: model.soundscapeMuted ? "speaker.wave.2" : "speaker.slash",
                action: { [weak self] in self?.model.toggleSoundscapeMute() }
            ))
        }
        l[l.count - 1].separatorAfter = true
        l += [
            MenuLine(title: "History…", shortcut: "⌘Y", key: "y", symbol: "chart.bar", action: { [weak self] in self?.windows.showHistory() }),
            MenuLine(title: "Settings…", shortcut: "⌘,", key: ",", symbol: "gearshape", action: { [weak self] in self?.windows.showSettings() }, separatorAfter: true),
            MenuLine(title: "Quit Ekagra", shortcut: "⌘Q", key: "q", symbol: "power", action: { NSApp.terminate(nil) }),
        ]
        return l
    }
}

/// A borderless, transparent panel that can take keyboard focus.
final class FloatingPanel: NSPanel {
    init<V: View>(content: V) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isMovable = false
        hidesOnDeactivate = false
        let host = NSHostingView(rootView: ThemeRoot { content })
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
    }
    var onClose: (() -> Void)?
    var shouldIgnoreResignKey: (() -> Bool)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onClose?() ?? orderOut(nil) }
    override func resignKey() {
        super.resignKey()
        if shouldIgnoreResignKey?() == true { return }
        // Dismiss transient menu-bar panels when switching away (e.g. ⌘Tab), matching macOS popovers.
        DispatchQueue.main.async { [weak self] in
            if let self, !self.isKeyWindow, self.shouldIgnoreResignKey?() != true { self.onClose?() }
        }
    }
}
