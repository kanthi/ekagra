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

    init(model: AppModel, windows: WindowManager) {
        self.model = model
        self.windows = windows
        super.init()
        if let b = item.button {
            b.target = self
            b.action = #selector(clicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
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
        let fraction = engine.fractionLeft(at: now)
        let glyph: Glyph.State
        if engine.isPaused { glyph = .paused }
        else if engine.phase == .ready, engine.justFinished != nil { glyph = .done }
        else if engine.phase == .ready, engine.kind == .focus { glyph = .idle }
        else if engine.kind.isBreak { glyph = .rest }
        else { glyph = .focus(fraction) }

        let display = model.settings.menuBarDisplay
        let waitingText = engine.phase == .ready && engine.justFinished != nil
            ? (engine.kind.isBreak ? "Break" : "Focus") : HistoryMath.clock(engine.remaining(at: now))
        let title = display == .glyphOnly ? "" : waitingText
        let image = display == .timeOnly ? nil : Glyph.image(display == .glyphOnly && !(glyph == .paused) ? .arc(fraction) : glyph)
        if b.image !== image { b.image = image }
        if title != lastTitle {
            lastTitle = title
            b.attributedTitle = NSAttributedString(string: title.isEmpty ? "" : " " + title, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            ])
        }
        let label = "Ekagra, \(engine.kind.title), \(waitingText)"
        if label != lastLabel { lastLabel = label; b.setAccessibilityLabel(label) }
    }
    private var lastLabel = ""

    @objc private func clicked() {
        let ev = NSApp.currentEvent
        if ev?.type == .rightMouseUp || ev?.modifierFlags.contains(.control) == true { showMenu() } else { togglePanel() }
    }

    // MARK: Panel and drop-down

    private var menuPanel: FloatingPanel?

    func togglePanel() { panel?.isVisible == true ? closePanel() : showPanel() }

    func showPanel() {
        closeMenu()
        if panel == nil {
            panel = FloatingPanel(content: PanelView(model: model,
                                                     openHistory: { [weak self] in self?.closePanel(); self?.windows.showHistory() },
                                                     openSettings: { [weak self] in self?.closePanel(); self?.windows.showSettings() }))
            panel?.onClose = { [weak self] in self?.closePanel() }
        }
        if let panel { present(panel) }
    }

    /// Drops the panel rather than keeping it hidden, so a closed panel doesn't follow the clock.
    /// It is rebuilt on the next click.
    func closePanel() {
        panel?.orderOut(nil)
        panel = nil
        dropMonitor()
    }

    func showMenu() {
        closePanel()
        closeMenu()
        if LookStore.shared.theme.nativeWindows { showSystemMenu(); return }
        let p = FloatingPanel(content: MenuView(model: model, lines: menuLines(), close: { [weak self] in self?.closeMenu() }))
        p.onClose = { [weak self] in self?.closeMenu() }
        menuPanel = p
        present(p)
    }

    func closeMenu() {
        menuPanel?.orderOut(nil)
        menuPanel = nil
        dropMonitor()
    }

    /// Drops a panel under the menu-bar item. The card has 36 pt of shadow room on each side.
    private func present(_ p: FloatingPanel) {
        guard let b = item.button, let bw = b.window else { return }
        p.contentView?.layoutSubtreeIfNeeded()
        var size = p.contentView?.fittingSize ?? .zero
        if size.width < 50 || size.height < 50 { size = NSSize(width: 388, height: 620) }
        let anchor = bw.convertToScreen(b.convert(b.bounds, to: nil))
        var x = anchor.midX - size.width / 2
        if let screen = bw.screen { x = min(max(x, screen.visibleFrame.minX - 30), screen.visibleFrame.maxX - size.width + 30) }
        p.setFrame(NSRect(x: x, y: anchor.minY - size.height + 30, width: size.width, height: size.height), display: true)
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        b.highlight(true)
        dropMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel(); self?.closeMenu() }
        }
    }

    private func dropMonitor() {
        if panel?.isVisible != true, menuPanel?.isVisible != true { item.button?.highlight(false) }
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
    }

    /// Apple Glass: the real system menu, with SF Symbols.
    private func showSystemMenu() {
        guard let b = item.button else { return }
        let m = NSMenu()
        let head = NSMenuItem(title: "\(model.kind.title) · \(model.roundText) · \(HistoryMath.clock(model.remaining)) left", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        if !model.label.isEmpty, !model.kind.isBreak {
            let l = NSMenuItem(title: "“\(model.label)”", action: nil, keyEquivalent: "")
            l.isEnabled = false
            m.addItem(l)
        }
        m.addItem(.separator())
        for line in menuLines() {
            let it = NSMenuItem(title: line.title, action: line.action == nil ? nil : #selector(runMenuLine(_:)),
                                keyEquivalent: line.key.map { String($0) } ?? "")
            it.target = self
            it.isEnabled = line.enabled && line.action != nil
            if let action = line.action { it.representedObject = ActionBox(action) }
            if let symbol = line.symbol { it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
            if !line.hint.isEmpty { it.title += " (\(line.hint))" }
            m.addItem(it)
            if line.separatorAfter { m.addItem(.separator()) }
        }
        b.highlight(true)
        m.popUp(positioning: nil, at: NSPoint(x: 0, y: b.isFlipped ? b.bounds.height + 5 : -5), in: b)
        b.highlight(false)
    }

    @objc private func runMenuLine(_ sender: NSMenuItem) { (sender.representedObject as? ActionBox)?.run() }

    private func menuLines() -> [MenuLine] {
        // HIG Menus: title-style capitalization, no articles, icons for every item in a group or none.
        // Start/Pause shows the global shortcut, not ⌘P, which belongs to Print.
        let s = model.settings
        var l: [MenuLine] = [
            MenuLine(title: "Today · \(model.today.focusCount) focus · \(HistoryMath.duration(minutes: model.today.minutes))"),
            MenuLine(title: model.sync.shortStatus(s.syncMethod, iCloud: model.store.status), separatorAfter: true),
            MenuLine(title: model.primaryTitle, shortcut: s.shortcut(for: .toggle)?.display ?? "",
                     symbol: model.engine.isRunning ? "pause.fill" : "play.fill", action: { [weak self] in self?.model.toggle() }),
            MenuLine(title: model.kind.isBreak ? "Skip Break" : "Skip to Break", shortcut: s.shortcut(for: .skip)?.display ?? "",
                     symbol: "forward.fill", action: { [weak self] in self?.model.skip() }),
            MenuLine(title: "Restart Interval", symbol: "arrow.counterclockwise", action: { [weak self] in self?.model.restart() }),
        ]
        if model.engine.canDelay {
            let left = TimerEngine.maxDelaysPerBreak - model.engine.delaysThisBreak
            l.append(MenuLine(title: "Add 5 Minutes", shortcut: s.shortcut(for: .delay)?.display ?? "", hint: "\(left) left",
                              symbol: "plus.circle", action: { [weak self] in self?.model.delay() }))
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

/// Holds a menu item's action.
final class ActionBox: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}

/// A borderless, transparent panel that can take keyboard focus (for the label field).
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
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onClose?() ?? orderOut(nil) }
}
