import AppKit
import Combine
import EkagraCore
@preconcurrency import UserNotifications

/// Break alerts as system notifications, for people who choose Notification instead of Full screen.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let model: AppModel
    private var bag = Set<AnyCancellable>()
    private var center: UNUserNotificationCenter? {
        // UNUserNotificationCenter needs a real app bundle; `swift run` has none.
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    init(model: AppModel) {
        self.model = model
        super.init()
        guard let c = center else { return }
        c.delegate = self
        // A notification only makes sense while its moment lasts: remove it once the break (or focus) has started.
        // Observe model state transitions rather than the 1 Hz clock so nothing runs per second while ticking.
        model.objectWillChange
            .receive(on: RunLoop.main)
            .map { [weak model] _ in model.map { Self.waiting($0) } ?? "" }
            .removeDuplicates()
            .sink { [weak self] w in
                guard let c = self?.center else { return }
                if w != "break" { c.removeDeliveredNotifications(withIdentifiers: ["breakDue"]) }
                if w != "focus" { c.removeDeliveredNotifications(withIdentifiers: ["breakOver"]) }
            }
            .store(in: &bag)
        let start = UNNotificationAction(identifier: "start", title: "Start Break")
        let delay = UNNotificationAction(identifier: "delay", title: "+5 min")
        let skip = UNNotificationAction(identifier: "skip", title: "Skip Break")
        let startFocus = UNNotificationAction(identifier: "startFocus", title: "Start focus")
        c.setNotificationCategories([
            UNNotificationCategory(identifier: "breakDue", actions: [start, delay, skip], intentIdentifiers: []),
            UNNotificationCategory(identifier: "breakOver", actions: [startFocus], intentIdentifiers: []),
        ])
    }

    /// "break" while a break waits to be started, "focus" while the next focus waits, "" otherwise.
    private static func waiting(_ m: AppModel) -> String {
        guard m.engine.phase == .ready else { return "" }
        return m.engine.kind.isBreak ? "break" : "focus"
    }

    func postBreakDue() {
        let what = model.label.isEmpty ? "" : " on “\(model.label)”"
        post(id: "breakDue", title: "Focus done",
             body: "\(model.settings.focusMinutes) minutes\(what). Your \(model.kind.title.lowercased()) is ready.")
    }

    func postBreakOver() {
        post(id: "breakOver", title: "Break's over", body: "Ready for the next \(model.settings.focusMinutes) minutes?")
    }

    private func post(id: String, title: String, body: String) {
        guard let c = center else { return }
        c.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.categoryIdentifier = id
            c.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        await MainActor.run {
            // Ignore actions from a notification whose moment has passed.
            let w = Self.waiting(model)
            if ["start", "delay", "skip"].contains(action), w != "break" { return }
            if action == "startFocus", w != "focus" { return }
            switch action {
            case "start": model.startBreak()
            case "delay": model.delay()
            case "skip": model.skip()
            case "startFocus": model.startFocus()
            default: break
            }
        }
    }
}
