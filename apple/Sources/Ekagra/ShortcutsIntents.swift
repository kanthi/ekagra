import AppIntents
import EkagraCore
import Foundation

/// Native Apple Shortcuts actions for Ekagra.
/// All intents run silently without bringing windows to the foreground (`openAppWhenRun = false`),
/// so users can chain macOS Focus Mode, Slack status, music, or automations effortlessly.

struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Focus"
    static var description = IntentDescription("Starts or resumes a focus interval in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            if model.engine.kind.isBreak {
                model.skip()
            } else if model.engine.isPaused {
                model.toggle()
            } else if model.engine.phase == .ready {
                model.startFocus()
            }
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct PauseResumeIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause or Resume Timer"
    static var description = IntentDescription("Pauses a running interval, resumes a paused one, or finishes focus overtime.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            model.toggle()
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct SkipIntervalIntent: AppIntent {
    static var title: LocalizedStringResource = "Skip Interval"
    static var description = IntentDescription("Moves to the next focus or break interval in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            model.skip()
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct StartBreakIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Break"
    static var description = IntentDescription("Begins a break immediately in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            if model.engine.kind == .focus {
                model.skip()
            }
            if model.engine.kind.isBreak, !model.engine.isRunning {
                model.startBreak()
            }
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct GetStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Ekagra Status"
    static var description = IntentDescription("Returns the current focus or break state and remaining time.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct EkagraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: [
                "Start focus in \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Start Focus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: PauseResumeIntent(),
            phrases: [
                "Pause \(.applicationName)",
                "Resume \(.applicationName)",
            ],
            shortTitle: "Pause or Resume",
            systemImageName: "playpause"
        )
        AppShortcut(
            intent: StartBreakIntent(),
            phrases: [
                "Start a break in \(.applicationName)",
                "Take a break in \(.applicationName)",
            ],
            shortTitle: "Start Break",
            systemImageName: "cup.and.saucer"
        )
        AppShortcut(
            intent: SkipIntervalIntent(),
            phrases: [
                "Skip interval in \(.applicationName)",
            ],
            shortTitle: "Skip Interval",
            systemImageName: "forward.end"
        )
        AppShortcut(
            intent: GetStatusIntent(),
            phrases: [
                "Check \(.applicationName) status",
            ],
            shortTitle: "Get Status",
            systemImageName: "clock"
        )
    }
}

@MainActor
private enum EkagraIntentStatus {
    static func describe(_ model: AppModel) -> String {
        let now = Date()
        let kind = model.kind.title
        let round = "Round \(model.roundText)"
        if model.isOvertime {
            return "Focus overtime · +\(HistoryMath.clock(model.engine.overtimeElapsed(at: now))) (\(round))"
        }
        let clock = HistoryMath.clock(model.engine.remaining(at: now))
        switch model.engine.phase {
        case .ready:
            if model.breakDeferredForCall {
                return "\(kind) paused for call · \(clock)"
            }
            return "\(kind) ready · \(clock) (\(round))"
        case .running:
            return "\(kind) · \(clock) left (\(round))"
        case .paused:
            if model.pausedForIdle {
                return "\(kind) paused while away · \(clock) left"
            }
            return "\(kind) paused · \(clock) left (\(round))"
        case .overtime:
            return "Focus overtime · +\(HistoryMath.clock(model.engine.overtimeElapsed(at: now))) (\(round))"
        }
    }
}
