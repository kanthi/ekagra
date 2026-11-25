import AppKit
import ServiceManagement
import SwiftUI

/// Test hooks: the `ekagra://` commands and the `EKAGRA_*` overrides. They are compiled in only when
/// built with `-DEKAGRA_TEST_HOOKS` (used by `scripts/tart/deploy.sh`) and enabled only when launched
/// with `EKAGRA_TEST_HOOKS=1`. Release and App Store builds compile them out completely.
enum TestHooks {
    #if EKAGRA_TEST_HOOKS
    static let enabled = ProcessInfo.processInfo.environment["EKAGRA_TEST_HOOKS"] == "1"
    static func env(_ key: String) -> String? { enabled ? ProcessInfo.processInfo.environment[key] : nil }
    #else
    static let enabled = false
    static func env(_ key: String) -> String? { nil }
    #endif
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
