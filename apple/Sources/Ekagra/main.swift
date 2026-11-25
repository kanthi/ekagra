import AppKit
import EkagraCore

// Ekagra is a menu-bar app (LSUIElement): no Dock icon, no main window.
// Test hooks (used by scripts/tart, never needed in normal use). They are ignored unless the app is
// launched with EKAGRA_TEST_HOOKS=1 (see TestHooks in System.swift):
//   EKAGRA_SECONDS_PER_MINUTE=2   interval lengths count seconds instead of minutes
//   EKAGRA_SUPPORT_DIR=name       history folder inside Application Support (default: Ekagra)
//   EKAGRA_AUTOSTART=1            start a focus interval at launch
//   ekagra://panel | menu | settings | history | start | pause | start-break | start-focus | skip | delay | end-break | hide-break | headsup | close-windows | quit
//   ekagra://theme/<id> | appearance/<system|light|dark> | timer/<style|default>
#if EKAGRA_TEST_HOOKS
if let v = TestHooks.env("EKAGRA_SECONDS_PER_MINUTE"), let n = Double(v), n.isFinite, n > 0 {
    EkagraSettings.secondsPerMinute = n
}
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
