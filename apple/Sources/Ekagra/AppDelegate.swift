import AppKit
import EkagraCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?
    private(set) var model: AppModel!
    private var statusItem: StatusItemController!
    private var headsUp: HeadsUpController!
    private var overlay: BreakOverlayController!
    private var windows: WindowManager!
    private var floatingTimer: FloatingTimerController!
    private var notifier: Notifier!

    func applicationWillTerminate(_ notification: Notification) {
        model?.flushSettings()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if EKAGRA_TEST_HOOKS
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        let store = HistoryStore()
        model = AppModel(store: store)
        windows = WindowManager(model: model)
        notifier = Notifier(model: model)
        headsUp = HeadsUpController(model: model)
        overlay = BreakOverlayController(model: model)
        statusItem = StatusItemController(model: model, windows: windows)

        model.onEvent = { [weak self] event in self?.handle(event) }
        floatingTimer = FloatingTimerController(model: model)
        model.onOverlayChange = { [weak self] in
            self?.overlay.sync()
            self?.floatingTimer.sync()
        }
        model.onFloatingTimerChange = { [weak self] in self?.floatingTimer.sync() }
        model.onResetSettings = { [weak self] in self?.floatingTimer.resetPlacements() }
        floatingTimer.sync()
        model.onShortcutsChange = { [weak self] in self?.applyShortcuts() }
        applyShortcuts()
        installMainMenu()
        model.sync.start()

        #if EKAGRA_TEST_HOOKS
        if TestHooks.env("EKAGRA_AUTOSTART") == "1" { model.toggle() }
        #endif
    }

    /// Standard macOS menu bar (Ekagra, Edit, Window) so ⌘W, ⌘,, ⌘Y, ⌘H, ⌘M, ⌘Q and standard
    /// Edit shortcuts work natively whenever Settings or History is open.
    private func installMainMenu() {
        let main = NSMenu()

        // App menu
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Ekagra")
        appMenu.addItem(withTitle: "About Ekagra", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(settings)
        let history = NSMenuItem(title: "History…", action: #selector(openHistoryFromMenu), keyEquivalent: "y")
        history.target = self
        appMenu.addItem(history)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Ekagra", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Ekagra", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        // Edit menu
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        // Window menu
        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(.separator())
        winMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        winItem.submenu = winMenu
        main.addItem(winItem)

        NSApp.mainMenu = main
        NSApp.windowsMenu = winMenu
    }

    @objc private func openSettingsFromMenu() { windows.showSettings() }
    @objc private func openHistoryFromMenu() { windows.showHistory() }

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

    func performIntentAction(_ action: (AppModel) -> String) -> String {
        guard let model else { return "Ekagra is starting up." }
        let message = action(model)
        overlay?.sync()
        statusItem?.refresh()
        return message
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

    #if EKAGRA_TEST_HOOKS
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
    #endif
}
