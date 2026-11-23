import AppKit
import EkagraCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var model: AppModel!
    private var statusItem: StatusItemController!
    private var headsUp: HeadsUpController!
    private var overlay: BreakOverlayController!
    private var windows: WindowManager!
    private var notifier: Notifier!

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = HistoryStore()
        model = AppModel(store: store)
        windows = WindowManager(model: model)
        notifier = Notifier(model: model)
        headsUp = HeadsUpController(model: model)
        overlay = BreakOverlayController(model: model)
        statusItem = StatusItemController(model: model, windows: windows)

        model.onEvent = { [weak self] event in self?.handle(event) }
        model.onOverlayChange = { [weak self] in self?.overlay.sync() }
        model.onShortcutsChange = { [weak self] in self?.applyShortcuts() }
        applyShortcuts()
        model.sync.start()

        if TestHooks.env("EKAGRA_AUTOSTART") == "1" { model.toggle() }
    }

    /// Opening Ekagra again (Finder, Spotlight, Launchpad) shows Settings. Apple notes that macOS may
    /// hide menu-bar items, behind the notch or in a crowded menu bar, so the app must stay reachable without one.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { windows.showSettings() }
        return false
    }

    private func applyShortcuts() {
        HotKeys.shared.apply(model.settings.shortcuts) { [weak self] action in self?.run(action) }
    }

    private func run(_ action: ShortcutAction) {
        switch action {
        case .toggle: model.toggle()
        case .skip: model.skip()
        case .panel: statusItem.togglePanel()
        case .delay: if model.engine.canDelay { model.delay() } else { NSSound.beep() }
        }
        overlay.sync()
        statusItem.refresh()
    }

    private func handle(_ event: AppModel.UIEvent) {
        switch event {
        case .headsUp: headsUp.show()
        case .breakDue:
            if model.settings.breakAlert == .notification { notifier.postBreakDue() }
        case .breakOver:
            if model.settings.breakAlert == .notification { notifier.postBreakOver() }
        }
        overlay.sync()
        statusItem.refresh()
    }

    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: s), url.scheme == "ekagra", TestHooks.enabled else { return }
        switch url.host ?? "" {
        case "panel": statusItem.togglePanel()
        case "menu": statusItem.showMenu()
        case "settings": windows.showSettings()
        case "history": windows.showHistory()
        case "start", "pause": model.toggle()
        case "start-break": model.startBreak()
        case "start-focus": model.startFocus()
        case "skip": model.skip()
        case "delay": model.delay()
        case "end-break": model.endBreakEarly()
        case "hide-break": model.hideOverlay()
        case "headsup": headsUp.show()
        case "close-windows": windows.closeAll()
        case "quit": NSApp.terminate(nil)
        // ekagra://sync/choose | sync/now | sync/off | sync/folder, ekagra://export, ekagra://import
        case "sync":
            switch url.lastPathComponent {
            case "choose": model.sync.chooseFolder()
            case "now": model.sync.syncNow()
            case "off": model.settings.syncMethod = .off
            case "folder": model.settings.syncMethod = .folder
            default: break
            }
        case "export": model.sync.exportBackup()
        case "import": model.sync.importBackup()
        // ekagra://theme/forest, ekagra://appearance/dark, ekagra://timer/ring (or timer/default)
        case "theme": if let v = ThemeID(rawValue: url.lastPathComponent) { model.settings.theme = v }
        case "appearance": if let v = AppearanceChoice(rawValue: url.lastPathComponent) { model.settings.appearance = v }
        case "timer": model.settings.timerStyle = TimerStyle(rawValue: url.lastPathComponent)
        default: break
        }
        overlay.sync()
    }
}
