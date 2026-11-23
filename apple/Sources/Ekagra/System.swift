import AppKit
import ServiceManagement
import SwiftUI

/// Test hooks: the `ekagra://` commands and the `EKAGRA_*` overrides. They work only when the app is
/// launched with `EKAGRA_TEST_HOOKS=1`, as the VM scripts do. A normal launch ignores them, so no web
/// page or other app can drive Ekagra through its URL scheme.
enum TestHooks {
    static let enabled = ProcessInfo.processInfo.environment["EKAGRA_TEST_HOOKS"] == "1"
    static func env(_ key: String) -> String? { enabled ? ProcessInfo.processInfo.environment[key] : nil }
}

/// "Open at login", through `SMAppService`. macOS lists Ekagra under System Settings → General →
/// Login Items, where the user can turn it off at any time. Off until the user turns it on.
@MainActor
final class LoginItem: ObservableObject {
    static let shared = LoginItem()
    @Published private(set) var status: SMAppService.Status = SMAppService.mainApp.status

    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    var binding: Binding<Bool> {
        Binding(get: { self.isOn }, set: { self.set($0) })
    }

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Ekagra: could not change the login item: \(error.localizedDescription)")
        }
        refresh()
    }

    func refresh() {
        let s = SMAppService.mainApp.status
        if s != status { status = s }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
